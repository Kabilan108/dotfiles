import json
import os
import subprocess
import sys
from pathlib import Path


def git(root: Path, *args: str) -> bytes:
    return subprocess.check_output(["git", "-C", root, *args])


def eligible(root: Path, project: Path) -> bool:
    common = project / ".git"
    if root == project or not common.is_dir():
        return False
    records = git(project, "worktree", "list", "--porcelain", "-z").split(b"\0\0")
    if not any(r.startswith(b"worktree " + bytes(root) + b"\0") for r in records):
        return False
    if (
        git(root, "rev-parse", "--path-format=absolute", "--git-common-dir")
        != bytes(common) + b"\n"
    ):
        return False
    rc = root / ".envrc"
    if rc.is_symlink() or not rc.is_file():
        return False
    if not git(root, "ls-files", "--", ".envrc"):
        return False
    if git(root, "status", "--porcelain", "--", ".envrc"):
        return False
    content = git(root, "show", "HEAD:.envrc")
    return (
        content in (b"use flake\n", b"# shellcheck shell=bash\nuse flake\n")
        and rc.read_bytes() == content
    )


def main() -> None:
    for name in list(os.environ):
        if name.startswith("GIT_"):
            del os.environ[name]
    root = Path.cwd()
    status = json.loads(subprocess.check_output(["direnv", "status", "--json"]))
    rc = status["state"]["foundRC"]
    if not rc or rc["path"] != str(root / ".envrc"):
        print("direnv-bootstrap: no local .envrc, skipping", file=sys.stderr)
        return
    if rc["allowed"] == 0:
        return
    if rc["allowed"] != 1:
        print("direnv-bootstrap: leaving .envrc blocked", file=sys.stderr)
        return
    projects = json.loads(Path(sys.argv[1]).read_text())
    if not any(eligible(root, (Path.home() / path).resolve()) for path in projects):
        print(
            "direnv-bootstrap: manual review required for this checkout",
            file=sys.stderr,
        )
        return
    subprocess.run(["direnv", "allow", str(root / ".envrc")], check=True)


if __name__ == "__main__":
    main()
