from __future__ import annotations

import importlib.util
import json
import os
import shlex
import subprocess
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
    import sys

    sys.modules["burst"] = module
    loader.exec_module(module)
    return module


burst = load()


class FakeVm:
    def __init__(self, object_id: str) -> None:
        self.object_id = object_id
        self.stopped = False

    def terminate(self) -> None:
        self.stopped = True


class FakeCloud:
    def __init__(self, running: int = 0) -> None:
        self.vms = [FakeVm(f"sb-{n}") for n in range(running)]

    def running(self) -> list[FakeVm]:
        return [vm for vm in self.vms if not vm.stopped]

    def create(self, *_: object) -> FakeVm:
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
        other = burst.Project(root=self.repo, project="q")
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

    def test_sync_removes_only_files_that_left_the_project(self) -> None:
        work, home = self.home / "work", self.home / "vm-home"
        home.mkdir()
        script = burst.SYNC.replace("/work", str(work)).replace(
            "/tmp/burst-", f"{self.home}/burst-"
        )
        for names in (["keep", "gone"], ["keep", "new"]):
            for name in names:
                self.write(name)
            archive = burst.pack(self.repo, names)
            archive.replace(self.home / "burst-src.tar")
            environment = {**os.environ, "HOME": str(home)}
            subprocess.run(["bash", "-c", script], check=True, env=environment)
            (work / "target").mkdir(exist_ok=True)
            (work / "target/artifact").touch()
            stamp = (work / "keep").stat().st_mtime_ns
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
