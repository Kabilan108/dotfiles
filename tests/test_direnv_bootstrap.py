import json
import os
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

SCRIPT = Path(__file__).resolve().parents[1] / "home/direnv-bootstrap.py"


class BootstrapTest(unittest.TestCase):
    def setUp(self) -> None:
        temporary = TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        home = Path(temporary.name)
        self.env = {"HOME": str(home), "PATH": os.environ["PATH"]}
        self.repo = home / "dotfiles"
        self.tree = home / "work tree"
        self.config = home / "trusted.json"
        self.config.write_text(json.dumps({"dotfiles": "refs/remotes/origin/nixos"}))
        self.repo.mkdir()
        self.git("init", "-q")
        (self.repo / ".envrc").write_text("# shellcheck shell=bash\nuse flake\n")
        (self.repo / "flake.nix").write_text("{}\n")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.git("update-ref", "refs/remotes/origin/nixos", "HEAD")
        self.git("worktree", "add", "-qb", "t3/test", str(self.tree))

    def git(self, *args: str) -> None:
        subprocess.run(
            ["git", "-c", "user.name=Test", "-c", "user.email=test@example.org", *args],
            cwd=self.tree if self.tree.exists() else self.repo,
            env=self.env,
            check=True,
        )

    def check(self, allowed: bool, path: Path | None = None) -> None:
        cwd = path or self.tree
        result = subprocess.run(
            [sys.executable, "-I", SCRIPT, self.config],
            cwd=cwd,
            env=self.env,
            capture_output=True,
            check=False,
        )
        self.assertEqual(result.returncode == 0, allowed, result.stderr)
        status = subprocess.check_output(
            ["direnv", "status", "--json"], cwd=cwd, env=self.env
        )
        self.assertEqual(
            json.loads(status)["state"]["foundRC"]["allowed"] == 0, allowed
        )

    def test_fresh_and_repeat(self) -> None:
        self.check(True)
        self.check(True)
        (self.tree / ".envrc").write_text("use flake\ndotenv\n")
        self.check(False)

    def test_primary_and_foreign(self) -> None:
        self.check(False, self.repo)
        other = self.repo.parent / "other"
        self.git("clone", "-q", str(self.repo), str(other))
        self.check(False, other)

    def test_untrusted_commit(self) -> None:
        (self.tree / "flake.nix").write_text("{ changed = true; }")
        self.check(False)
        self.git("commit", "-qam", "external")
        self.check(False)

    def test_staged_and_symlink(self) -> None:
        rc = self.tree / ".envrc"
        rc.write_text("use flake\n")
        self.git("add", ".envrc")
        self.check(False)
        rc.unlink()
        rc.symlink_to(self.repo / ".envrc")
        self.check(False)

    def test_block(self) -> None:
        subprocess.run(["direnv", "deny", "."], cwd=self.tree, env=self.env, check=True)
        self.check(False)


if __name__ == "__main__":
    unittest.main()
