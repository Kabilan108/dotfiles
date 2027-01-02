import json
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
TF = ROOT / "bin/tf"
AGENT_IBMCLOUD = ROOT / "bin/agent-ibmcloud"
IBM_REFERENCE = "op://Moberg Infra/IBM Cloud Agents/credential"
SYSTEM_PATH = "/run/current-system/sw/bin:/usr/bin:/bin"

FAKE_AGENT_OP = f"""#!{sys.executable}
import json, os, sys
from pathlib import Path

state = Path(os.environ["STUB_DIR"])
argv = sys.argv[1:]
env_file = next(a.split("=", 1)[1] for a in argv if a.startswith("--env-file="))
with (state / "agent-op.jsonl").open("a") as calls:
    calls.write(json.dumps({{
        "argv": argv,
        "env_file": env_file,
        "env_file_text": Path(env_file).read_text(),
    }}) + "\\n")
if argv[0] != "run" or "--" not in argv:
    sys.exit(64)
command = argv[argv.index("--") + 1:]
env = dict(os.environ)
for line in Path(env_file).read_text().splitlines():
    key, value = line.split("=", 1)
    value = value.strip('"')
    env[key] = "resolved:" + value if value.startswith("op://") else value
os.execvpe(command[0], command, env)
"""

WATCHED_PREFIXES = ("TF_VAR_", "AWS_", "IBMCLOUD_", "BLUEMIX_", "OTHER_", "OP_")

FAKE_TOOL = f"""#!{sys.executable}
import json, os, sys
from pathlib import Path

state = Path(os.environ["STUB_DIR"])
name = Path(sys.argv[0]).name
argv = sys.argv[1:]
with (state / "tools.jsonl").open("a") as calls:
    calls.write(json.dumps({{
        "tool": name,
        "argv": argv,
        "cwd": os.getcwd(),
        "stdin_tty": sys.stdin.isatty(),
        "env": {{k: v for k, v in os.environ.items() if k.startswith({WATCHED_PREFIXES!r})}},
    }}) + "\\n")

if name == "ibmcloud":
    home = Path(os.environ.get("IBMCLOUD_HOME", "/nonexistent"))
    if argv[:2] == ["iam", "oauth-tokens"]:
        if (home / "session").exists():
            print("IAM token:  Bearer fake-access-token")
            sys.exit(0)
        print("FAILED\\nNot logged in.")
        sys.exit(1)
    if argv[:1] == ["login"]:
        if (state / "login-fail").exists():
            print("FAILED\\nbad key")
            sys.exit(9)
        if os.environ.get("IBMCLOUD_API_KEY") != "resolved:{IBM_REFERENCE}":
            sys.exit(8)
        (home / "session").write_text("ok")
        print("Authenticating...\\nOK")
        sys.exit(0)
print(name + " ran")
sys.exit(int((state / "exit-code").read_text()) if (state / "exit-code").exists() else 0)
"""


def write_executable(path: Path, text: str) -> None:
    path.write_text(text)
    path.chmod(path.stat().st_mode | stat.S_IXUSR)


def git_repo(path: Path, origin: str) -> None:
    path.mkdir(parents=True, exist_ok=True)
    subprocess.run(["git", "init", "-q", str(path)], check=True)
    subprocess.run(
        ["git", "-C", str(path), "remote", "add", "origin", origin], check=True
    )


class WrapperCase(unittest.TestCase):
    temp: tempfile.TemporaryDirectory[str]
    root: Path
    stubs: Path
    fakebin: Path

    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.stubs = self.root / "stubs"
        self.stubs.mkdir()
        self.fakebin = self.root / "fakebin"
        self.fakebin.mkdir()
        write_executable(self.fakebin / "agent-op", FAKE_AGENT_OP)

    def tearDown(self) -> None:
        self.temp.cleanup()

    def add_tool(self, name: str) -> None:
        write_executable(self.fakebin / name, FAKE_TOOL)

    def env(self, extra: dict[str, str] | None = None) -> dict[str, str]:
        env = {
            "HOME": str(self.root / "home"),
            "PATH": f"{self.fakebin}:{SYSTEM_PATH}",
            "STUB_DIR": str(self.stubs),
            "XDG_RUNTIME_DIR": str(self.root / "run"),
            "XDG_STATE_HOME": str(self.root / "state"),
        }
        (self.root / "run").mkdir(exist_ok=True)
        env.update(extra or {})
        return env

    def run_wrapper(
        self,
        script: Path,
        *args: str,
        cwd: Path,
        code: int = 0,
        extra: dict[str, str] | None = None,
    ) -> subprocess.CompletedProcess[str]:
        result = subprocess.run(
            [str(script), *args],
            cwd=cwd,
            env=self.env(extra),
            capture_output=True,
            text=True,
            stdin=subprocess.DEVNULL,
            check=False,
        )
        self.assertEqual(result.returncode, code, result.stdout + result.stderr)
        return result

    def calls(self, name: str) -> list[dict[str, Any]]:
        path = self.stubs / name
        if not path.exists():
            return []
        return [json.loads(line) for line in path.read_text().splitlines()]


class Tf(WrapperCase):
    dev: Path
    checkout: Path
    env_file: Path

    def setUp(self) -> None:
        super().setUp()
        self.add_tool("terraform")
        self.dev = self.root / "dev-server"
        git_repo(self.dev, "git@ssh.bitbucket.org:moberg-analytics/dev-server.git")
        self.checkout = self.dev / "moberg-mcp-terraform"
        git_repo(
            self.checkout,
            "git@bitbucket.org:moberg-analytics/moberg-mcp-terraform.git",
        )
        (self.checkout / "environments/penn/ks").mkdir(parents=True)
        (self.dev / "config").mkdir()
        self.env_file = self.dev / "config/infrastructure.env.op"
        self.env_file.write_text(
            "TF_VAR_VAULT_ADDRESS=https://vault.example.test\n"
            'TF_VAR_VAULT_TOKEN="op://Moberg Infra/Vault/token"\n'
            "export AWS_ACCESS_KEY_ID=op://Moberg Infra/COS HMAC/access key id\n"
            "  AWS_SECRET_ACCESS_KEY=op://Moberg Infra/COS HMAC/secret access key\n"
            "IBMCLOUD_API_KEY=op://Moberg Infra/IBM Cloud/credential\n"
            "OTHER_SECRET=op://Moberg Infra/Other/credential\n"
        )

    def test_runs_terraform_with_only_backend_keys(self) -> None:
        workdir = self.checkout / "environments/penn/ks"
        (self.stubs / "exit-code").write_text("3")
        result = self.run_wrapper(
            TF,
            "plan",
            "-out",
            "plan.bin",
            cwd=workdir,
            code=3,
            extra={"AWS_SESSION_TOKEN": "inherited", "OTHER_INHERITED": "kept"},
        )
        self.assertEqual(result.stdout, "terraform ran\n")

        [op_call] = self.calls("agent-op.jsonl")
        env_arg = f"--env-file={op_call['env_file']}"
        self.assertEqual(
            op_call["argv"],
            [
                "run",
                env_arg,
                "--",
                "env",
                "-u",
                "AWS_SESSION_TOKEN",
                "-u",
                "AWS_SECURITY_TOKEN",
                str(self.fakebin / "terraform"),
                "plan",
                "-out",
                "plan.bin",
            ],
        )
        self.assertEqual(
            op_call["env_file_text"],
            "TF_VAR_VAULT_ADDRESS=https://vault.example.test\n"
            'TF_VAR_VAULT_TOKEN="op://Moberg Infra/Vault/token"\n'
            "AWS_ACCESS_KEY_ID=op://Moberg Infra/COS HMAC/access key id\n"
            "AWS_SECRET_ACCESS_KEY=op://Moberg Infra/COS HMAC/secret access key\n",
        )
        self.assertFalse(Path(op_call["env_file"]).parent.exists())

        [tool] = self.calls("tools.jsonl")
        self.assertEqual(tool["cwd"], str(workdir))
        self.assertEqual(
            tool["env"],
            {
                "OTHER_INHERITED": "kept",
                "TF_VAR_VAULT_ADDRESS": "https://vault.example.test",
                "TF_VAR_VAULT_TOKEN": "resolved:op://Moberg Infra/Vault/token",
                "AWS_ACCESS_KEY_ID": "resolved:op://Moberg Infra/COS HMAC/access key id",
                "AWS_SECRET_ACCESS_KEY": "resolved:op://Moberg Infra/COS HMAC/secret access key",
            },
        )

    def test_accepts_https_remotes(self) -> None:
        for repo, url in [
            (self.dev, "https://bitbucket.org/moberg-analytics/dev-server.git"),
            (
                self.checkout,
                "ssh://git@ssh.bitbucket.org:443/moberg-analytics/moberg-mcp-terraform",
            ),
        ]:
            subprocess.run(
                ["git", "-C", str(repo), "remote", "set-url", "origin", url],
                check=True,
            )
        self.run_wrapper(TF, "init", cwd=self.checkout)
        self.assertEqual(len(self.calls("tools.jsonl")), 1)

    def test_refuses_other_projects(self) -> None:
        unrelated = self.dev / "moberg-mcp-installer"
        git_repo(unrelated, "git@bitbucket.org:moberg-analytics/moberg-mcp-installer.git")
        impostor = self.root / "other/moberg-mcp-terraform"
        git_repo(impostor, "git@bitbucket.org:someone/moberg-mcp-terraform.git")
        loose = self.root / "loose/moberg-mcp-terraform"
        git_repo(loose, "git@bitbucket.org:moberg-analytics/moberg-mcp-terraform.git")
        (loose.parent / "config").mkdir()
        (loose.parent / "config/infrastructure.env.op").write_text(
            self.env_file.read_text()
        )
        renamed = self.dev / "terraform-copy"
        git_repo(renamed, "git@bitbucket.org:moberg-analytics/moberg-mcp-terraform.git")
        plain = self.root / "plain"
        plain.mkdir()

        for cwd in [self.dev, unrelated, impostor, loose, renamed, plain]:
            with self.subTest(cwd=cwd):
                self.run_wrapper(TF, "plan", cwd=cwd, code=2)
        self.assertEqual(self.calls("agent-op.jsonl"), [])
        self.assertEqual(self.calls("tools.jsonl"), [])

    def test_refuses_incomplete_or_unsafe_env_files(self) -> None:
        text = self.env_file.read_text()
        cases = {
            "missing": text.replace("TF_VAR_VAULT_TOKEN", "#TF_VAR_VAULT_TOKEN"),
            "duplicate": text + "AWS_ACCESS_KEY_ID=op://x/y/z\n",
            "expansion": text.replace(
                "https://vault.example.test", "${VAULT_ADDR}"
            ),
        }
        for name, content in cases.items():
            with self.subTest(name):
                self.env_file.write_text(content)
                result = self.run_wrapper(TF, "plan", cwd=self.checkout, code=2)
                self.assertIn("infrastructure.env.op", result.stderr)
        self.env_file.unlink()
        self.run_wrapper(TF, "plan", cwd=self.checkout, code=2)
        self.assertEqual(self.calls("agent-op.jsonl"), [])

    def test_requires_terraform_on_path(self) -> None:
        (self.fakebin / "terraform").unlink()
        result = self.run_wrapper(TF, "plan", cwd=self.checkout, code=2)
        self.assertIn("terraform is not on PATH", result.stderr)
        self.assertEqual(self.calls("agent-op.jsonl"), [])

    def test_help_needs_no_checkout(self) -> None:
        result = self.run_wrapper(TF, "--tf-help", cwd=self.root)
        self.assertIn("infrastructure.env.op", result.stdout)
        self.run_wrapper(TF, cwd=self.root, code=2)
        self.assertEqual(self.calls("agent-op.jsonl"), [])


class AgentIbmcloud(WrapperCase):
    agent_home: Path

    def setUp(self) -> None:
        super().setUp()
        self.add_tool("ibmcloud")
        self.agent_home = self.root / "state/agent-ibmcloud"

    def inherited(self) -> dict[str, str]:
        return {
            "IBMCLOUD_API_KEY": "inherited-key",
            "IBMCLOUD_CR_TOKEN": "inherited-cr-token",
            "IBMCLOUD_CR_PROFILE": "inherited-profile",
            "IBMCLOUD_HOME": str(self.root / "interactive"),
            "IBMCLOUD_TRACE": "true",
            "BLUEMIX_API_KEY": "inherited-bluemix-key",
        }

    def test_logs_in_once_with_the_agent_key(self) -> None:
        result = self.run_wrapper(
            AGENT_IBMCLOUD,
            "resource",
            "groups",
            cwd=self.root,
            extra=self.inherited(),
        )
        self.assertEqual(result.stdout, "ibmcloud ran\n")
        self.assertIn("Authenticating", result.stderr)
        self.assertNotIn("fake-access-token", result.stdout + result.stderr)
        self.assertEqual(stat.S_IMODE(self.agent_home.stat().st_mode), 0o700)

        [op_call] = self.calls("agent-op.jsonl")
        reference = ROOT / "config/agent-ibmcloud/api-key.env.op"
        self.assertEqual(Path(op_call["env_file"]).resolve(), reference)
        self.assertEqual(
            op_call["env_file_text"], f'IBMCLOUD_API_KEY="{IBM_REFERENCE}"\n'
        )
        self.assertEqual(
            op_call["argv"][2:],
            [
                "--",
                str(self.fakebin / "ibmcloud"),
                "login",
                "-a",
                "https://cloud.ibm.com",
                "--no-region",
                "-q",
            ],
        )

        check, login, command = self.calls("tools.jsonl")
        clean = {
            "IBMCLOUD_HOME": str(self.agent_home),
            "IBMCLOUD_TRACE": "false",
            "IBMCLOUD_VERSION_CHECK": "false",
        }
        self.assertEqual(check["argv"], ["iam", "oauth-tokens", "-q"])
        self.assertEqual(check["env"], clean)
        self.assertEqual(
            login["env"], clean | {"IBMCLOUD_API_KEY": f"resolved:{IBM_REFERENCE}"}
        )
        self.assertFalse(login["stdin_tty"])
        self.assertEqual(command["argv"], ["resource", "groups"])
        self.assertEqual(command["env"], clean)
        for call in self.calls("tools.jsonl") + self.calls("agent-op.jsonl"):
            self.assertNotIn(f"resolved:{IBM_REFERENCE}", " ".join(call["argv"]))

        self.run_wrapper(AGENT_IBMCLOUD, "target", cwd=self.root)
        self.assertEqual(len(self.calls("agent-op.jsonl")), 1)
        self.assertEqual(
            [c["argv"] for c in self.calls("tools.jsonl")[3:]],
            [["iam", "oauth-tokens", "-q"], ["target"]],
        )

    def test_local_commands_skip_the_session(self) -> None:
        for args in [[], ["help"], ["--version"], ["plugin", "list"], ["logout"]]:
            with self.subTest(args=args):
                self.run_wrapper(AGENT_IBMCLOUD, *args, cwd=self.root)
        self.assertEqual(self.calls("agent-op.jsonl"), [])
        self.assertEqual(
            [c["argv"][:1] for c in self.calls("tools.jsonl")],
            [[], ["help"], ["--version"], ["plugin"], ["logout"]],
        )

    def test_refuses_login_and_token_output(self) -> None:
        for args in [["login", "--apikey", "x"], ["iam", "oauth-tokens"]]:
            with self.subTest(args=args):
                self.run_wrapper(AGENT_IBMCLOUD, *args, cwd=self.root, code=2)
        self.assertEqual(self.calls("agent-op.jsonl"), [])
        self.assertEqual(self.calls("tools.jsonl"), [])

    def test_failed_login_stops_the_command(self) -> None:
        (self.stubs / "login-fail").write_text("")
        result = self.run_wrapper(AGENT_IBMCLOUD, "target", cwd=self.root, code=9)
        self.assertIn("login failed (exit 9)", result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertEqual(
            [c["argv"][0] for c in self.calls("tools.jsonl")], ["iam", "login"]
        )

    def test_help_is_offline(self) -> None:
        result = self.run_wrapper(AGENT_IBMCLOUD, "--agent-help", cwd=self.root)
        self.assertIn("plugin install", result.stdout)
        self.assertEqual(self.calls("tools.jsonl"), [])


if __name__ == "__main__":
    unittest.main()
