from __future__ import annotations

import importlib.util
import json
import os
import shlex
import shutil
import signal
import subprocess
import sys
import tarfile
import tempfile
import time
import unittest
from importlib.machinery import SourceFileLoader
from pathlib import Path
from types import ModuleType
from unittest import mock

SCRIPT = Path(__file__).resolve().parents[1] / "bin/burst"


def load() -> ModuleType:
    loader = SourceFileLoader("burst", str(SCRIPT))
    spec = importlib.util.spec_from_loader("burst", loader)
    assert spec is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules["burst"] = module
    loader.exec_module(module)
    return module


burst = load()


class FakeVm:
    def __init__(self, object_id: str) -> None:
        self.object_id = object_id
        self.stopped = False
        self.failures = 0
        self.filesystem = mock.Mock()

    def terminate(self) -> None:
        if self.failures:
            self.failures -= 1
            raise OSError("network")
        self.stopped = True


class Missing(Exception):
    pass


class FakeCloud:
    def __init__(self, running: int = 0) -> None:
        self.vms = [FakeVm(f"sb-{n}") for n in range(running)]
        self.expired: set[str] = set()
        self.commands: list[str] = []
        self.images = 0

    def failures(self) -> tuple[type[Exception], ...]:
        return (OSError,)

    def missing(self) -> tuple[type[Exception], ...]:
        return (Missing,)

    def base_image(self) -> str:
        return "base"

    def image(self, image_id: str) -> str:
        return image_id

    def end(self, vm: FakeVm) -> None:
        vm.terminate()

    def send(self, vm: FakeVm, local: Path, remote: str) -> None:
        vm.filesystem.copy_from_local(str(local), remote)

    def receive(self, vm: FakeVm, remote: str, local: Path) -> None:
        vm.filesystem.copy_to_local(remote, str(local))

    def save(self, _: FakeVm) -> str:
        self.images += 1
        return f"im-{self.images}"

    def execute(self, vm: FakeVm, script: str, *_: object) -> int:
        self.commands.append(script)
        return 0

    def running(self) -> list[FakeVm]:
        return [vm for vm in self.vms if not vm.stopped]

    def create(self, image: str, *_: object) -> FakeVm:
        if image in self.expired:
            raise Missing(image)
        self.vms.append(FakeVm(f"sb-{len(self.vms)}"))
        return self.vms[-1]


class BurstTest(unittest.TestCase):
    def setUp(self) -> None:
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = Path(folder.name)
        self.repo = self.home / "repo"
        self.repo.mkdir()
        subprocess.run(["git", "init", "-q"], cwd=self.repo, check=True)
        for name, value in (
            ("STATE", self.home / "state"),
            ("CONFIG", self.home / "config.toml"),
        ):
            patcher = mock.patch.object(burst, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def write(self, name: str, text: str = "x") -> None:
        path = self.repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def test_credentials_and_ignored_files_stay_here(self) -> None:
        for name in (
            ".env",
            "app/.env.local",
            ".envrc",
            "certs/site.key",
            "src/token.rs",
            "out/big",
            "deleted",
        ):
            self.write(name)
        self.write(".gitignore", "out/\n")
        subprocess.run(["git", "add", "-A"], cwd=self.repo, check=True)
        (self.repo / "deleted").unlink()
        self.write("untracked.txt")
        sent, held = burst.source_files(self.repo, burst.Settings().exclude_files)
        self.assertEqual(sent, [".gitignore", "src/token.rs", "untracked.txt"])
        self.assertEqual(held, [".env", ".envrc", "app/.env.local", "certs/site.key"])

    def test_archive_keeps_links_and_modes(self) -> None:
        self.write("run.sh")
        (self.repo / "run.sh").chmod(0o755)
        (self.repo / "link").symlink_to("run.sh")
        path = burst.pack(self.repo, ["link", "run.sh"])
        self.addCleanup(path.unlink)
        with tarfile.open(path) as archive:
            self.assertEqual(archive.getmember("link").linkname, "run.sh")
            self.assertEqual(archive.getmember("run.sh").mode & 0o777, 0o755)

    def test_image_changes_with_locks_and_recipe_only(self) -> None:
        self.write("sub/Cargo.lock", "one")
        self.write("src/main.rs", "one")
        files = ["src/main.rs", "sub/Cargo.lock"]
        project = burst.Project(root=self.repo, project="p")
        key = burst.image_key(project, files)
        self.write("src/main.rs", "two")
        self.assertEqual(burst.image_key(project, files), key)
        other = burst.Project(root=self.repo, project="p", identity="elsewhere/p")
        self.assertNotEqual(burst.image_key(other, files), key)
        project.prepare = "cargo build"
        self.assertNotEqual(burst.image_key(project, files), key)
        project.prepare = ""
        self.write("sub/Cargo.lock", "two")
        self.assertNotEqual(burst.image_key(project, files), key)

    def test_unknown_settings_are_refused(self) -> None:
        burst.CONFIG.write_text("max_vm = 3\n")
        with self.assertRaisesRegex(burst.BurstError, "unknown setting max_vm"):
            burst.load_settings()

    def test_excluded_projects_never_go_to_the_cloud(self) -> None:
        project = burst.Project(root=self.repo, project="p")
        for pattern in (str(self.home), str(self.repo), f"{self.home}/re*"):
            with self.assertRaisesRegex(burst.BurstError, "exclude_projects"):
                burst.refuse_excluded(
                    project, burst.Settings(exclude_projects=[pattern])
                )
        burst.refuse_excluded(
            project, burst.Settings(exclude_projects=[str(self.home / "rep")])
        )

    def test_spending_counts_today_and_stops_at_a_lost_jobs_timeout(self) -> None:
        now = 100 * 3600.0
        base = {"cpu": 10, "memory": 0, "timeout": 7200}
        jobs = {
            "over_midnight": {**base, "started": now - 3 * 3600, "ended": now - 3600},
            "running": {**base, "started": now - 1800},
            "lost": {**base, "started": now - 2.5 * 3600},
        }
        spent = burst.spent_since(jobs, now - 2 * 3600, now)
        self.assertAlmostEqual(spent, (1 + 0.5 + 1.5) * 10 * burst.CORE_HOUR)

    def admit(self, cloud: FakeCloud, settings: object) -> object:
        project = burst.Project(root=self.repo, project="p")
        return burst.machine(
            cloud, settings, project, burst.Size(8, 16, 60), None, "job"
        )

    def test_limits_refuse_before_a_vm_starts(self) -> None:
        cloud = FakeCloud(running=2)
        with (
            self.assertRaisesRegex(burst.BurstError, "max_vms"),
            self.admit(cloud, burst.Settings(max_vms=2)),
        ):
            pass
        with (
            self.assertRaisesRegex(burst.BurstError, "daily_usd"),
            self.admit(cloud, burst.Settings(daily_usd=0)),
        ):
            pass
        self.assertEqual(len(cloud.vms), 2)

    def test_the_vm_stops_and_is_closed_when_the_job_fails(self) -> None:
        cloud = FakeCloud()
        with self.assertRaises(RuntimeError), self.admit(cloud, burst.Settings()):
            raise RuntimeError
        self.assertEqual(cloud.running(), [])
        (job,) = json.loads((burst.STATE / "jobs.json").read_text()).values()
        self.assertLessEqual(job["ended"], time.time())

    def test_running_jobs_reserve_their_full_cost(self) -> None:
        cloud = FakeCloud()
        one = burst.hourly(8, 16) / 60
        settings = burst.Settings(daily_usd=one * 1.5)
        with (
            self.admit(cloud, settings),
            self.assertRaisesRegex(burst.BurstError, "reserved"),
            self.admit(cloud, settings),
        ):
            pass
        with self.admit(cloud, settings):
            pass

    def test_stopping_a_vm_is_retried(self) -> None:
        cloud = FakeCloud()
        with (
            mock.patch.object(burst.time, "sleep"),
            self.admit(cloud, burst.Settings()) as vm,
        ):
            vm.failures = 2
        self.assertTrue(vm.stopped)

    def test_a_signal_during_cleanup_waits_for_it(self) -> None:
        cloud = FakeCloud()
        with (
            self.assertRaises(KeyboardInterrupt),
            self.admit(cloud, burst.Settings()) as vm,
        ):
            stop = vm.terminate

            def interrupted() -> None:
                os.kill(os.getpid(), signal.SIGINT)
                stop()

            vm.terminate = interrupted
        self.assertTrue(vm.stopped)

    def run_in_cloud(self, cloud: FakeCloud, *words: str, out: str = "") -> int:
        chosen = ["--out", out] if out else []
        args = burst.parser().parse_args(["run", "--cloud", *chosen, "--", *words])
        project = burst.load_project(self.repo)
        with (
            mock.patch.object(burst, "Cloud", return_value=cloud),
            mock.patch.object(burst.Path, "cwd", return_value=self.repo),
        ):
            return burst.run_cloud(args, project, burst.Settings(), " ".join(words))

    def test_an_expired_image_is_replaced(self) -> None:
        self.write("Cargo.lock", "one")
        cloud = FakeCloud()
        self.assertEqual(self.run_in_cloud(cloud, "first-job"), 0)
        cloud.expired.add("im-1")
        self.assertEqual(self.run_in_cloud(cloud, "same-inputs"), 0)
        cloud.expired.add("im-2")
        self.write("Cargo.lock", "two")
        self.assertEqual(self.run_in_cloud(cloud, "new-lockfile"), 0)
        self.assertEqual(cloud.running(), [])

    def test_a_vm_lost_midway_does_not_run_the_command_again(self) -> None:
        cloud = FakeCloud()
        run = cloud.execute

        def lost(vm: FakeVm, script: str, *sinks: object) -> int:
            run(vm, script, *sinks)
            if "deploy-once" in script:
                raise Missing("stopped")
            return 0

        cloud.execute = lost
        with self.assertRaisesRegex(burst.BurstError, "before the command finished"):
            self.run_in_cloud(cloud, "deploy-once")
        self.assertEqual(sum("deploy-once" in script for script in cloud.commands), 1)
        self.assertEqual(cloud.running(), [])

    def test_worktrees_and_links_of_an_excluded_project_are_refused(self) -> None:
        self.write("a")
        who = ["-c", "user.name=t", "-c", "user.email=t@t"]
        subprocess.run(["git", "add", "-A"], cwd=self.repo, check=True)
        subprocess.run(["git", *who, "commit", "-qm", "x"], cwd=self.repo, check=True)
        elsewhere = self.home / "elsewhere"
        subprocess.run(
            ["git", "worktree", "add", "-q", str(elsewhere)], cwd=self.repo, check=True
        )
        (self.home / "link").symlink_to(self.repo)
        for pattern in (self.repo, self.home / "link"):
            settings = burst.Settings(exclude_projects=[str(pattern)])
            with self.assertRaisesRegex(burst.BurstError, "exclude_projects"):
                burst.refuse_excluded(burst.load_project(elsewhere), settings)

    def test_repositories_are_told_apart_by_full_origin(self) -> None:
        found = []
        for origin in (
            "git@github.com:one/api.git",
            "https://github.com/one/api",
            "https://github.com/two/api",
        ):
            subprocess.run(
                ["git", "config", "remote.origin.url", origin],
                cwd=self.repo,
                check=True,
            )
            found.append(burst.load_project(self.repo).identity)
        self.assertEqual(
            found, ["github.com/one/api", "github.com/one/api", "github.com/two/api"]
        )

    def test_outputs_cannot_touch_git_or_leave_the_project(self) -> None:
        for path in (".", "", ".git", "a/.git/config", "../x", "/etc/x"):
            with self.subTest(path), self.assertRaises(burst.BurstError):
                burst.check_outputs([path])
        burst.check_outputs(["reports", "a/b.txt"])
        self.assertIsNone(
            burst.without_git(tarfile.TarInfo("sub/.git/config"), str(self.repo))
        )

    def test_local_jobs_report_signals_and_die_with_burst(self) -> None:
        project = burst.Project(root=self.repo, project="p", shell="")
        self.assertEqual(
            burst.run_local(project, "kill -SEGV $$"), 128 + signal.SIGSEGV
        )
        code = "import sys; sys.path.insert(0, sys.argv[1]); import test_burst as t; t.signal.signal(15, t.burst.interrupted); t.burst.run_local(t.burst.Project(root=t.Path('.'), shell=''), 'sleep 98.7 & echo $!; wait')"
        child = subprocess.Popen(
            [sys.executable, "-c", code, str(Path(__file__).parent)],
            stdout=subprocess.PIPE,
            text=True,
        )
        assert child.stdout is not None
        sleeper = Path("/proc") / child.stdout.readline().strip()
        self.assertTrue(sleeper.exists())
        child.terminate()
        self.assertEqual(child.wait(), 128 + signal.SIGTERM)
        child.stdout.close()
        self.assertFalse(
            sleeper.exists() and "sleep" in (sleeper / "cmdline").read_text()
        )

    def test_a_vm_lost_while_copying_back_keeps_the_exit_code(self) -> None:
        cloud = FakeCloud()
        run = cloud.execute

        def lost(vm: FakeVm, script: str, *sinks: object) -> int:
            run(vm, script, *sinks)
            if "burst-out.tar" in script:
                raise Missing("stopped")
            return 3 if "the-job" in script else 0

        cloud.execute = lost
        self.assertEqual(self.run_in_cloud(cloud, "the-job", out="reports"), 3)

    def test_every_output_is_tried_and_none_reaches_git_through_a_link(self) -> None:
        self.write("r/x")
        (self.repo / "g").symlink_to(".git")
        before = (self.repo / ".git/config").read_text()
        cloud = FakeCloud()
        vm = cloud.create("base")

        def copy(_: str, local: str) -> None:
            with tarfile.open(local, "w") as archive:
                archive.add(self.repo / "r/x", "made/x")
                archive.add(self.repo / "r/x", "g/config")

        vm.filesystem.copy_to_local = copy
        project = burst.Project(root=self.repo, project="p")
        with self.assertRaisesRegex(burst.BurstError, "through a link"):
            burst.fetch(vm, cloud, project, ["g", "made"])
        self.assertTrue((self.repo / "made/x").exists())
        self.assertEqual((self.repo / ".git/config").read_text(), before)

    def test_a_vm_that_is_already_gone_counts_as_stopped(self) -> None:
        cloud = FakeCloud()
        with self.admit(cloud, burst.Settings()) as vm:
            vm.terminate = mock.Mock(side_effect=Missing)
        vm.terminate.assert_called_once()
        (job,) = json.loads((burst.STATE / "jobs.json").read_text()).values()
        self.assertIn("ended", job)

    def test_stubborn_local_children_are_killed(self) -> None:
        project = burst.Project(root=self.repo, project="p", shell="")
        script = (
            "(trap '' TERM; echo $BASHPID > pid; while :; do sleep 0.1; done) & wait"
        )

        def alarm(*_: object) -> None:
            raise SystemExit(1)

        previous = signal.signal(signal.SIGALRM, alarm)
        self.addCleanup(signal.signal, signal.SIGALRM, previous)
        signal.setitimer(signal.ITIMER_REAL, 0.5)
        with (
            mock.patch.object(burst, "in_terminal", return_value=False),
            self.assertRaises(SystemExit),
        ):
            burst.run_local(project, f"cd {shlex.quote(str(self.repo))}; {script}")
        child = Path("/proc") / (self.repo / "pid").read_text().strip() / "stat"
        self.assertTrue(not child.exists() or child.read_text().split()[2] == "Z")

    def test_commands_survive_quoting_into_the_vm(self) -> None:
        project = burst.Project(
            root=self.repo, project="p", shell="", env={"GREETING": "it's $HOME"}
        )
        script = burst.in_shell(project, "printf '%s|' \"$GREETING\" 'a b'")
        local = script.replace("cd /work/", f"cd {shlex.quote(str(self.repo))}/")
        done = subprocess.run(
            ["bash", "-c", local],
            capture_output=True,
            text=True,
            check=True,
            env=dict(os.environ),
        )
        self.assertEqual(done.stdout, "it's $HOME|a b|")

    def test_flake_shells_resolve_from_any_folder(self) -> None:
        project = burst.Project(root=self.repo, project="p", shell=".#rust")
        self.assertEqual(
            burst.shell_argv(project, "/work", "x")[:3],
            ["nix", "develop", "/work#rust"],
        )
        project.shell = "nixpkgs#hello"
        self.assertEqual(burst.shell_argv(project, "/work", "x")[2], "nixpkgs#hello")

    def sync(self, script: str, home: Path, names: list[str]) -> None:
        archive = burst.pack(self.repo, names)
        archive.replace(self.home / "burst-src.tar")
        environment = {**os.environ, "HOME": str(home)}
        subprocess.run(["bash", "-c", script], check=True, env=environment)

    def test_sync_removes_only_files_that_left_the_project(self) -> None:
        work, home = self.home / "work", self.home / "vm-home"
        home.mkdir()
        script = burst.SYNC.replace("/work", str(work)).replace(
            "/tmp/burst-", f"{self.home}/burst-"
        )
        for names in (["keep", "gone"], ["keep", "new"]):
            for name in names:
                self.write(name)
            self.sync(script, home, names)
            (work / "target").mkdir(exist_ok=True)
            (work / "target/artifact").touch()
            stamp = (work / "keep").stat().st_mtime_ns
        (self.repo / "new").unlink()
        self.write(".gitignore", "forced\n")
        self.write("forced")
        self.write("swap/deep/file")
        self.sync(script, home, [".gitignore", "forced", "keep", "swap/deep/file"])
        shutil.rmtree(self.repo / "swap")
        (self.repo / "swap").symlink_to("keep")
        self.sync(script, home, [".gitignore", "forced", "keep", "swap"])
        self.assertTrue((work / "swap").is_symlink())
        tracked = subprocess.run(
            ["git", "ls-files"], cwd=work, capture_output=True, text=True, check=True
        ).stdout
        self.assertIn("forced", tracked.split())
        (work / "swap").unlink()
        (work / "forced").unlink()
        (work / ".gitignore").unlink()
        self.write("new")
        self.sync(script, home, ["keep", "new"])
        self.assertEqual(
            {p.name for p in work.iterdir()} - {".git"}, {"keep", "new", "target"}
        )
        self.assertTrue((work / "target/artifact").exists())
        self.assertEqual((work / "keep").stat().st_mtime_ns, stamp)

    def test_a_busy_machine_has_no_room(self) -> None:
        settings = burst.Settings()
        cases = (
            (64, 0, 0, None),
            (5, 0, 0, "available"),
            (64, 40, 0, "memory"),
            (64, 0, 40, "disk"),
        )
        for free, memory, disk, expected in cases:
            stalls = {"memory": memory, "io": disk}
            with (
                self.subTest(expected),
                mock.patch.object(burst, "available_gib", return_value=free),
                mock.patch.object(burst, "stall", side_effect=stalls.get),
            ):
                reason = burst.no_room(settings)
                self.assertTrue(
                    reason is None if expected is None else expected in reason
                )


if __name__ == "__main__":
    unittest.main()
