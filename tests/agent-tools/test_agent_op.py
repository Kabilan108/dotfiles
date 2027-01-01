import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
AGENT_OP = ROOT / "bin/agent-op"
FAKE_TOKEN = "ops_fake_service_account_token"
SECRET = "s3cret-\"quoted\"\\value"
ESCAPED_SECRET = json.dumps(SECRET)[1:-1]

FAKE_OP = f"""#!{sys.executable}
import json, os, sys
from pathlib import Path

state = Path(os.environ["STUB_DIR"])
argv = sys.argv[1:]
stdin = sys.stdin.read() if argv[:2] in (["item", "create"], ["item", "edit"]) else None
with (state / "calls.jsonl").open("a") as calls:
    calls.write(json.dumps({{
        "argv": argv,
        "stdin": stdin,
        "token": os.environ.get("OP_SERVICE_ACCOUNT_TOKEN"),
        "op_vars": sorted(k for k in os.environ if k.startswith("OP_")),
    }}) + "\\n")

fail = state / "fail"
if fail.exists() and argv[:2] == fail.read_text().split():
    sys.stderr.write((state / "fail-stderr").read_text())
    sys.exit(7)

if argv[:2] == ["item", "list"]:
    sys.stdout.write((state / "list.json").read_text())
elif argv[:2] == ["item", "get"]:
    sys.stdout.write((state / "get.json").read_text())
elif argv[:2] in (["item", "create"], ["item", "edit"]):
    item = json.loads(stdin)
    item.setdefault("id", "newid")
    item["vault"] = {{"id": "v1", "name": argv[argv.index("--vault") + 1]}}
    sys.stderr.write("warning: saved " + stdin + "\\n")
    sys.stdout.write(json.dumps(item))
else:
    sys.stdout.write("passthrough\\n")
"""

EXISTING_ITEM: dict[str, Any] = {
    "id": "abc123",
    "title": "Deploy key",
    "category": "API_CREDENTIAL",
    "vault": {"id": "v1", "name": "Agent Tools"},
    "fields": [
        {
            "id": "credential",
            "type": "CONCEALED",
            "label": "credential",
            "value": "old-credential",
        },
        {
            "id": "hostname",
            "type": "STRING",
            "label": "hostname",
            "value": "db.internal",
        },
        {
            "id": "x1",
            "section": {"id": "s1"},
            "type": "CONCEALED",
            "label": "token",
            "value": "token-one-value",
        },
        {
            "id": "x2",
            "section": {"id": "s2"},
            "type": "CONCEALED",
            "label": "token",
            "value": "token-two-value",
        },
    ],
}


class AgentOpCase(unittest.TestCase):
    temp: tempfile.TemporaryDirectory[str]
    root: Path
    home: Path
    state: Path
    env: dict[str, str]

    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.home = self.root / "home"
        self.home.mkdir()
        self.state = self.root / "state"
        self.state.mkdir()
        fake_bin = self.root / "bin"
        fake_bin.mkdir()
        op = fake_bin / "op"
        op.write_text(FAKE_OP)
        op.chmod(0o755)
        self.env = {
            "HOME": str(self.home),
            "PATH": str(fake_bin) + ":" + os.environ["PATH"],
            "STUB_DIR": str(self.state),
            "XDG_RUNTIME_DIR": str(self.root),
            "OP_SESSION_inherited": "should-be-cleared",
        }
        self.items([EXISTING_ITEM])
        (self.state / "get.json").write_text(json.dumps(EXISTING_ITEM))

    def tearDown(self) -> None:
        self.temp.cleanup()

    def sign_in(self) -> None:
        env_dir = self.home / ".config/op-agents"
        env_dir.mkdir(parents=True)
        (env_dir / "env").write_text(f'OP_SERVICE_ACCOUNT_TOKEN="{FAKE_TOKEN}"\n')

    def items(self, items: list[dict[str, Any]]) -> None:
        summaries = [{"id": i["id"], "title": i["title"]} for i in items]
        (self.state / "list.json").write_text(json.dumps(summaries))

    def agent_op(
        self, *args: str, stdin: str | None = ""
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(AGENT_OP), *args],
            cwd=self.root,
            env=self.env,
            input=stdin,
            capture_output=True,
            text=True,
            check=False,
        )

    def calls(self) -> list[dict[str, Any]]:
        path = self.state / "calls.jsonl"
        if not path.exists():
            return []
        return [json.loads(line) for line in path.read_text().splitlines()]

    def writes(self) -> list[dict[str, Any]]:
        return [c for c in self.calls() if c["argv"][1] in ("create", "edit")]

    def assert_no_leak(
        self, result: subprocess.CompletedProcess[str], *secrets: str
    ) -> None:
        for secret in (SECRET, ESCAPED_SECRET, *secrets):
            self.assertNotIn(secret, result.stdout)
            self.assertNotIn(secret, result.stderr)
        for call in self.calls():
            for arg in call["argv"]:
                self.assertNotIn(SECRET, arg)
                self.assertNotIn(ESCAPED_SECRET, arg)


class LeakGuards(AgentOpCase):
    def refuse(self, *args: str, message: str, stdin: str | None = "") -> None:
        result = self.agent_op(*args, stdin=stdin)
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn(message, result.stderr)
        self.assertEqual(self.calls(), [])
        self.assertEqual(list(self.home.iterdir()), [])

    def test_env_file_cannot_expand_service_account_token(self) -> None:
        env_file = self.root / "command.env"
        env_file.write_text("X=${OP_SERVICE_ACCOUNT_TOKEN}\n")
        self.refuse(
            "run",
            f"--env-file={env_file}",
            "--",
            "true",
            message="variable expansion is not allowed",
        )

    def test_bare_command_before_separator_is_refused(self) -> None:
        self.refuse(
            "run",
            "printenv",
            "--",
            "true",
            message="is not allowed before run's '--'",
        )

    def test_env_file_flag_consumes_separator_as_value(self) -> None:
        self.refuse(
            "run",
            "--env-file",
            "--",
            "printenv",
            message="cannot read env file '--'",
        )

    def test_debug_is_refused_after_separator_consumed_as_config_value(self) -> None:
        self.refuse(
            "whoami",
            "--config",
            "--",
            "--debug",
            message="--debug is not allowed",
        )

    def test_read_and_delete_subcommands_stay_refused(self) -> None:
        cases = [
            (("item", "get", "Deploy key"), "'item get' is not allowed"),
            (("item", "delete", "Deploy key"), "'item delete' is not allowed"),
            (("read", "op://Agent Tools/x/y"), "'read' is not allowed"),
            (("environment", "list"), "'environment' is not allowed"),
            (("vault", "create", "x"), "'vault create' is not allowed"),
        ]
        for args, message in cases:
            with self.subTest(args=args):
                self.refuse(*args, message=message)


class ExistingBehavior(AgentOpCase):
    def setUp(self) -> None:
        super().setUp()
        self.sign_in()

    def test_list_commands_pass_through_with_service_account(self) -> None:
        listing = (self.state / "list.json").read_text()
        for args, stdout in (
            (("item", "list", "--vault", "Agent Tools"), listing),
            (("vault", "list"), "passthrough\n"),
            (("whoami",), "passthrough\n"),
        ):
            with self.subTest(args=args):
                result = self.agent_op(*args)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout, stdout)
                call = self.calls()[-1]
                self.assertEqual(call["argv"], list(args))
                self.assertEqual(call["token"], FAKE_TOKEN)
                self.assertEqual(
                    call["op_vars"],
                    ["OP_BIOMETRIC_UNLOCK_ENABLED", "OP_SERVICE_ACCOUNT_TOKEN"],
                )

    def test_run_hides_token_from_child_command(self) -> None:
        env_file = self.root / "command.env"
        env_file.write_text("X=op://Agent Tools/item/field\n")
        result = self.agent_op("run", f"--env-file={env_file}", "--", "printenv")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            self.calls()[-1]["argv"],
            [
                "run",
                f"--env-file={env_file}",
                "--",
                "env",
                "-u",
                "OP_SERVICE_ACCOUNT_TOKEN",
                "--",
                "printenv",
            ],
        )


class ItemCreate(AgentOpCase):
    def setUp(self) -> None:
        super().setUp()
        self.sign_in()

    def create(self, *extra: str, stdin: str | None = None) -> subprocess.CompletedProcess[str]:
        payload = json.dumps({"credential": SECRET, "hostname": "db.example", "api_key": SECRET})
        return self.agent_op(
            "item",
            "create",
            "--vault",
            "Agent Tools",
            "--title",
            "New key",
            "--category",
            "API Credential",
            *extra,
            stdin=payload if stdin is None else stdin,
        )

    def test_create_sends_values_on_stdin_only(self) -> None:
        result = self.create("--tags=agents,ci", "--url", "https://db.example")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            result.stdout,
            'created item newid "New key" in Agent Tools; fields: credential, hostname, api_key\n',
        )
        self.assertEqual(result.stderr, "")
        self.assert_no_leak(result)

        (write,) = self.writes()
        self.assertEqual(
            write["argv"],
            ["item", "create", "-", "--vault", "Agent Tools", "--format", "json"],
        )
        template = json.loads(write["stdin"])
        self.assertEqual(template["title"], "New key")
        self.assertEqual(template["category"], "API_CREDENTIAL")
        self.assertEqual(template["tags"], ["agents", "ci"])
        self.assertEqual(template["urls"], [{"href": "https://db.example", "primary": True}])
        self.assertEqual(
            template["fields"],
            [
                {"id": "credential", "label": "credential", "value": SECRET, "type": "CONCEALED"},
                {"id": "hostname", "label": "hostname", "value": "db.example", "type": "STRING"},
                {"label": "api_key", "type": "CONCEALED", "value": SECRET},
            ],
        )

    def test_create_refuses_existing_title(self) -> None:
        self.items([EXISTING_ITEM | {"title": "new KEY"}])
        result = self.create()
        self.assertEqual(result.returncode, 2)
        self.assertIn("already has 1 item(s) titled 'New key'", result.stderr)
        self.assertEqual(self.writes(), [])
        self.assert_no_leak(result)

    def test_op_failure_output_is_redacted(self) -> None:
        (self.state / "fail").write_text("item create")
        (self.state / "fail-stderr").write_text(
            f"[ERROR] bad field value {SECRET} / {ESCAPED_SECRET}\n"
        )
        result = self.create()
        self.assertEqual(result.returncode, 7)
        self.assertEqual(result.stderr, "agent-op: op item create failed (exit 7)\n")
        self.assert_no_leak(result)
        self.assertEqual([p.name for p in self.root.glob("agent-op.*")], [])


class RejectedWrites(AgentOpCase):
    def setUp(self) -> None:
        super().setUp()
        self.sign_in()

    def refuse(self, *args: str, message: str, stdin: str = '{"credential": "x"}') -> subprocess.CompletedProcess[str]:
        result = self.agent_op(*args, stdin=stdin)
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn(message, result.stderr)
        self.assertEqual(self.writes(), [])
        self.assert_no_leak(result)
        return result

    def test_argument_checks(self) -> None:
        create = ("item", "create", "--title", "T", "--category", "Password")
        cases = [
            ((*create, "--vault=Agent Tools", "--vault", "Moberg Dev"), "repeated --vault"),
            ((*create, "--vault", "Private"), "vault 'Private' is not writable"),
            ((*create, "--vault=Agent Tools", f"password={SECRET}"), "field assignments are not allowed"),
            ((*create, "--vault=Agent Tools", f"s.f[concealed]={SECRET}"), "field assignments are not allowed"),
            ((*create, "--vault=Agent Tools", f"--password={SECRET}"), "'--password' is not allowed"),
            ((*create, "--vault=Agent Tools", "--template=item.json"), "'--template' is not allowed"),
            ((*create, "--vault=Agent Tools", "--generate-password"), "'--generate-password' is not allowed"),
            ((*create, "--vault=Agent Tools", "--reveal"), "'--reveal' is not allowed"),
            (("item", "create", "--vault=Agent Tools", "--title=T", "--category=Document"), "category 'Document' is not allowed"),
            (("item", "create", "--vault=Agent Tools", "--category=Password"), "item create needs --title"),
            (("item", "create", "--title=T", "--category=Password"), "item create needs --vault"),
            (("item", "edit", "--vault=Agent Tools"), "needs an item title or id"),
            (("item", "edit", "--vault=Agent Tools", "a", "b"), "unexpected argument"),
            (("item", "edit", "--vault=Agent Tools", "--title=new", "a"), "'--title' is not allowed"),
            (("item", "edit", "--vault=Moberg Dev", "a", "--account=x"), "'--account' is not allowed"),
        ]
        for args, message in cases:
            with self.subTest(args=args):
                self.refuse(*args, message=message)
                self.assertEqual(self.calls(), [])

    def test_duplicate_keys_are_refused_before_sign_in(self) -> None:
        for action in (("create", "--title=T", "--category=Password"), ("edit", "abc123")):
            for key in ("credential", r"\u0063redential"):
                with self.subTest(action=action, key=key):
                    payload = '{"credential":"first","' + key + '":"second"}'
                    self.refuse("item", *action, "--vault=Agent Tools", stdin=payload, message="stdin must")
                    self.assertEqual(self.calls(), [])

    def test_payload_checks_do_not_echo_payload(self) -> None:
        create = ("item", "create", "--vault=Moberg Dev", "--title=T", "--category=Password")
        for payload in (
            "",
            "{}",
            f"not json {SECRET}",
            json.dumps({"password": SECRET}) + '\n{"password":"next"}',
            json.dumps([SECRET]),
            json.dumps({"password": [SECRET]}),
            json.dumps({"": SECRET}),
            json.dumps({"password": 5, "other": SECRET}),
        ):
            with self.subTest(payload=payload):
                self.refuse(*create, message="stdin must be a non-empty JSON object", stdin=payload)
                self.assertEqual(self.calls(), [])


class ItemEdit(AgentOpCase):
    def setUp(self) -> None:
        super().setUp()
        self.sign_in()

    def edit(self, ref: str, fields: dict[str, str]) -> subprocess.CompletedProcess[str]:
        return self.agent_op("item", "edit", "--vault", "Agent Tools", ref, stdin=json.dumps(fields))

    def test_edit_changes_named_field_and_keeps_others(self) -> None:
        result = self.edit("deploy KEY", {"credential": SECRET})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            result.stdout,
            'updated item abc123 "Deploy key" in Agent Tools; fields: credential, hostname, token, token\n',
        )
        self.assert_no_leak(result, "old-credential", "db.internal", "token-one-value", "token-two-value")

        (write,) = self.writes()
        self.assertEqual(write["argv"], ["item", "edit", "abc123", "--vault", "Agent Tools", "--format", "json"])
        sent = json.loads(write["stdin"])
        expected = json.loads(json.dumps(EXISTING_ITEM))
        expected["fields"][0]["value"] = SECRET
        self.assertEqual(sent, expected)
        self.assertIn(["item", "get", "abc123", "--vault", "Agent Tools", "--format", "json"], [c["argv"] for c in self.calls()])

    def test_get_failure_withholds_provider_output(self) -> None:
        (self.state / "fail").write_text("item get")
        (self.state / "fail-stderr").write_text(json.dumps(EXISTING_ITEM))
        result = self.edit("abc123", {"credential": SECRET})
        self.assertEqual(result.returncode, 7)
        self.assertEqual(result.stderr, "agent-op: op item get failed (exit 7)\n")
        self.assertEqual(self.writes(), [])

    def test_exact_id_wins_over_title(self) -> None:
        other = EXISTING_ITEM | {"id": "zzz", "title": "abc123"}
        self.items([EXISTING_ITEM, other])
        result = self.edit("abc123", {"hostname": "db2"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.writes()[0]["argv"][2], "abc123")

    def test_refused_edits(self) -> None:
        passkey_item = EXISTING_ITEM | {
            "fields": [*EXISTING_ITEM["fields"], {"id": "pk", "type": "PASSKEY", "label": "passkey"}]
        }
        alias = EXISTING_ITEM | {"fields": [EXISTING_ITEM["fields"][0] | {"label": "key"}]}
        file_item = EXISTING_ITEM | {"files": [{"id": "f1", "name": "cert.pem"}]}
        cases: list[tuple[list[dict[str, Any]], dict[str, Any], str, dict[str, str], str]] = [
            ([EXISTING_ITEM, EXISTING_ITEM | {"id": "dup"}], EXISTING_ITEM, "Deploy key", {"credential": SECRET}, "matches 2 items"),
            ([], EXISTING_ITEM, "Deploy key", {"credential": SECRET}, "matches 0 items"),
            ([EXISTING_ITEM], EXISTING_ITEM, "abc123", {"token": SECRET}, '2 fields match "token"'),
            ([EXISTING_ITEM], EXISTING_ITEM, "abc123", {"password": SECRET}, 'no field "password"'),
            ([EXISTING_ITEM], alias, "abc123", {"key": "one", "credential": "two"}, "same field"),
            ([EXISTING_ITEM], EXISTING_ITEM | {"id": "other"}, "abc123", {"credential": SECRET}, "unexpected item"),
            ([EXISTING_ITEM], {"id": "abc123", "fields": alias["fields"]}, "abc123", {"credential": SECRET}, "unexpected item"),
            ([EXISTING_ITEM], passkey_item, "abc123", {"credential": SECRET}, "has a passkey"),
            ([EXISTING_ITEM], file_item, "abc123", {"credential": SECRET}, "has files"),
        ]
        for items, got, ref, fields, message in cases:
            with self.subTest(message=message):
                (self.state / "calls.jsonl").unlink(missing_ok=True)
                self.items(items)
                (self.state / "get.json").write_text(json.dumps(got))
                result = self.edit(ref, fields)
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertIn(message, result.stderr)
                self.assertEqual(self.writes(), [])
                self.assert_no_leak(result, "old-credential")


if __name__ == "__main__":
    unittest.main()
