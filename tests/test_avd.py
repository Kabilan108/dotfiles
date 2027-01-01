import fcntl
import os
import shutil
import subprocess
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

AVD = Path(__file__).resolve().parents[1] / "bin/avd"


class WorktreeDevices(unittest.TestCase):
    home: Path
    data: Path
    avds: Path
    repo: Path
    linked: Path
    env: dict[str, str]

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.data = self.home / "storage"
        self.avds = self.home / "avd"
        self.repo = self.home / "example app"
        self.linked = self.home / "other"
        self.env = {
            "HOME": tmp.name,
            "PATH": f"{tmp.name}:{os.environ['PATH']}",
            "AVD_WORKTREE_HOME": str(self.data),
            "ANDROID_AVD_HOME": str(self.avds),
        }
        manager = self.home / "avdmanager"
        manager.write_text("""#!/usr/bin/env python3
import os
import signal
import sys
from pathlib import Path

name = sys.argv[sys.argv.index("-n") + 1]
device = Path(os.environ["ANDROID_AVD_HOME"]) / f"{name}.avd"
device.mkdir()
(device / "config.ini").write_text("hw.gpu.enabled=no\\n")
(Path(os.environ["ANDROID_AVD_HOME"]) / f"{name}.ini").write_text(f"path={device}\\n")
if conflict := os.getenv("CONFLICT"):
    (Path(conflict) / f"{name}.ini").write_text("path=/manual")
if interrupt := os.getenv("INTERRUPT"):
    os.kill(os.getppid(), getattr(signal, interrupt))
print("SDK output")
sys.exit(int(os.getenv("FAIL", "0")))
""")
        manager.chmod(0o755)
        self.repo.mkdir()
        self.git("init", "-q")
        self.git("-c", "user.name=test", "-c", "user.email=test@example.org",
                 "commit", "--allow-empty", "-qm", "start")
        self.git("worktree", "add", "-qd", str(self.linked))

    def git(self, *args: str) -> None:
        subprocess.run(["git", *args], cwd=self.repo, env=self.env, check=True)

    def avd(self, command: str, cwd: Path | None = None) -> str:
        return subprocess.run(
            [AVD, command], cwd=cwd or self.repo, env=self.env,
            capture_output=True, text=True, check=True,
        ).stdout.strip()

    def test_parallel_ensure_reuses_one_device_per_worktree(self) -> None:
        sub = self.repo / "sub"
        sub.mkdir()
        with ThreadPoolExecutor() as pool:
            first, again, other = pool.map(
                lambda cwd: self.avd("ensure", cwd), [self.repo, sub, self.linked]
            )
        self.assertEqual(first, again)
        self.assertNotEqual(first, other)
        self.assertEqual(len(list(self.avds.glob("*.ini"))), 2)
        device = self.data / f"{first}.avd"
        config = (device / "config.ini").read_text().splitlines()
        self.assertIn("hw.ramSize=3072", config)
        self.assertIn("hw.gpu.enabled=yes", config)
        self.assertNotIn("hw.gpu.enabled=no", config)
        self.assertIn("hw.gpu.mode=swiftshader", config)
        state = device / "userdata"
        state.write_text("saved")
        self.assertEqual(first, self.avd("ensure"))
        self.assertEqual(state.read_text(), "saved")
        self.assertIn(f"{other}\tstopped\t{self.linked}", self.avd("list"))

    def test_prune_respects_emulator_lock_and_live_worktrees(self) -> None:
        live = self.avd("ensure")
        name = self.avd("ensure", self.linked)
        manual = self.avds / "personal.ini"
        manual.touch()
        self.git("worktree", "remove", str(self.linked))
        with (self.data / f"{name}.avd/multiinstance.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_SH)
            self.assertIn(f"{name}\trunning", self.avd("list"))
            self.assertEqual(self.avd("prune"), "")
        self.assertIn(f"{name}\torphaned", self.avd("list"))
        self.assertEqual(self.avd("prune"), name)
        self.assertFalse((self.data / f"{name}.avd").exists())
        self.assertFalse((self.avds / f"{name}.ini").exists())
        self.assertTrue(manual.is_file())
        self.assertEqual(self.avd("ensure"), live)

    def test_registration_mismatch_protects_both_devices(self) -> None:
        name = self.avd("ensure", self.linked)
        ini = self.avds / f"{name}.ini"
        ini.write_text("path=/unrelated\n")
        with self.assertRaises(subprocess.CalledProcessError):
            self.avd("ensure", self.linked)
        self.git("worktree", "remove", str(self.linked))
        self.assertEqual(self.avd("prune"), "")
        self.assertEqual(ini.read_text(), "path=/unrelated\n")
        self.assertTrue((self.data / f"{name}.avd").is_dir())

    def test_recreated_worktree_starts_clean(self) -> None:
        first = self.avd("ensure", self.linked)
        self.git("worktree", "remove", str(self.linked))
        self.git("worktree", "add", "-qd", str(self.linked))
        second = self.avd("ensure", self.linked)
        self.assertNotEqual(first, second)
        self.assertIn(f"{first}\torphaned", self.avd("list"))
        self.assertEqual(self.avd("prune"), first)
        self.assertEqual(self.avd("ensure", self.linked), second)

    def test_different_repo_reusing_the_path(self) -> None:
        first = self.avd("ensure", self.linked)
        self.git("worktree", "remove", str(self.linked))
        self.git("init", "-q", str(self.linked))
        second = self.avd("ensure", self.linked)
        self.assertEqual(self.avd("prune"), first)
        self.assertEqual(self.avd("ensure", self.linked), second)

    def test_linked_checkout_replaces_main_repo(self) -> None:
        path = self.home / "app"
        self.git("init", "-q", str(path))
        first = self.avd("ensure", path)
        shutil.rmtree(path)
        self.git("worktree", "add", "-qd", str(path))
        second = self.avd("ensure", path)
        self.assertEqual(self.avd("prune"), first)
        self.assertIn(f"{second}\tstopped", self.avd("list"))

    def test_stale_git_metadata_after_checkout_replacement(self) -> None:
        first = self.avd("ensure", self.linked)
        shutil.rmtree(self.linked)
        self.assertEqual(self.avd("prune"), "")
        self.git("init", "-q", str(self.linked))
        second = self.avd("ensure", self.linked)
        self.assertEqual(self.avd("prune"), first)
        self.assertIn(f"{second}\tstopped", self.avd("list"))

    def test_conflicting_registration_during_creation(self) -> None:
        self.env["CONFLICT"] = str(self.avds)
        with self.assertRaises(subprocess.CalledProcessError):
            self.avd("ensure")
        (manual,) = self.avds.iterdir()
        self.assertEqual(manual.read_text(), "path=/manual")
        self.assertEqual(list(self.data.glob("*.avd")), [])

    def test_unowned_directory_survives_prune(self) -> None:
        name = self.avd("ensure", self.linked)
        marker = self.data / f"{name}.avd" / "worktree.json"
        marker.unlink()
        self.assertIn(f"{name}\tunknown", self.avd("list"))
        self.git("worktree", "remove", str(self.linked))
        self.assertEqual(self.avd("prune"), "")
        self.assertTrue((self.avds / f"{name}.ini").is_file())

    def test_sdk_deletion_allows_recreation(self) -> None:
        name = self.avd("ensure")
        (self.avds / f"{name}.ini").unlink()
        shutil.rmtree(self.data / f"{name}.avd")
        self.assertEqual(self.avd("ensure"), name)

    def test_interrupted_creation_can_be_retried(self) -> None:
        for sig in ("SIGTERM", "SIGKILL"):
            with self.subTest(signal=sig):
                self.env["INTERRUPT"] = sig
                with self.assertRaises(subprocess.CalledProcessError) as raised:
                    self.avd("ensure")
                self.assertEqual(raised.exception.returncode, 143 if sig == "SIGTERM" else -9)
                self.assertEqual(list(self.avds.iterdir()), [])
                if sig == "SIGTERM":
                    self.assertEqual(list(self.data.iterdir()), [self.data / ".lock"])
        del self.env["INTERRUPT"]
        self.assertTrue(self.avd("ensure").startswith("wt-example-app-"))

    def test_failed_creation_does_not_publish_or_block_retry(self) -> None:
        self.env["FAIL"] = "1"
        with self.assertRaises(subprocess.CalledProcessError):
            self.avd("ensure")
        self.assertEqual(list(self.avds.iterdir()), [])
        del self.env["FAIL"]
        self.assertTrue(self.avd("ensure").startswith("wt-example-app-"))
