from __future__ import annotations

import email.utils
import http.client
import importlib.machinery
import importlib.util
import json
import os
import tempfile
import threading
import time
import urllib.error
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from types import SimpleNamespace
from typing import Any, Self


def load_helper(path: Path) -> Any:
    loader = importlib.machinery.SourceFileLoader("stillsuit_agent_usage", str(path))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    if spec is None:
        raise RuntimeError("could not load agent usage helper")
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


class FakeResponse:
    def __init__(self, payload: dict[str, Any]) -> None:
        self.payload = payload

    def __enter__(self) -> Self:
        return self

    def __exit__(self, *args: object) -> None:
        return None

    def read(self) -> bytes:
        return json.dumps(self.payload).encode()


def main() -> None:
    helper_path = Path(__file__).resolve().parents[3] / "bin" / "stillsuit-agent-usage"
    helper = load_helper(helper_path)

    with tempfile.TemporaryDirectory(prefix="stillsuit-agent-usage-test-") as temp:
        root = Path(temp)
        home = root / "home"
        shadow = home / ".shadow-home-dirs"
        direct_claude = shadow / "claude--direct"
        t3_claude = shadow / "claude--t3" / ".claude"
        codex_shadow = shadow / "codex--rani"
        for directory in (direct_claude, t3_claude, codex_shadow):
            directory.mkdir(parents=True)
        (direct_claude / ".credentials.json").write_text("{}")
        (t3_claude / ".credentials.json").write_text("{}")
        (codex_shadow / "auth.json").write_text("{}")

        accounts = helper.discover_accounts(
            {"homeDir": str(home), "shadowRoot": str(shadow)}
        )
        by_id = {account["id"]: account for account in accounts}
        assert by_id["codex-default"]["configDir"] == str(home / ".codex")
        assert by_id["claude-default"]["configDir"] == str(home / ".claude")
        assert by_id["codex-rani"]["configDir"] == str(codex_shadow)
        assert by_id["claude-direct"]["configDir"] == str(direct_claude)
        assert by_id["claude-t3"]["configDir"] == str(t3_claude)
        original_which = helper.shutil.which
        helper.shutil.which = lambda name: None
        try:
            without_agy = helper.discover_accounts({"homeDir": str(home)})
        finally:
            helper.shutil.which = original_which
        assert all(account["provider"] != "antigravity" for account in without_agy), (
            "Antigravity is listed only when agy is installed"
        )

        antigravity_home = home / ".gemini" / "antigravity-cli"
        helper.shutil.which = lambda name: "/fixture/agy" if name == "agy" else None
        try:
            with_agy = helper.discover_accounts({"homeDir": str(home)})
        finally:
            helper.shutil.which = original_which
        assert [account["id"] for account in with_agy] == [
            "codex-default",
            "claude-default",
            "antigravity-default",
        ]
        assert with_agy[2]["configDir"] == str(antigravity_home)
        assert all(
            account["provider"] != "antigravity"
            for account in helper.discover_accounts(
                {
                    "homeDir": str(home),
                    "includeDefaults": False,
                    "accounts": [
                        {"provider": "antigravity", "configDir": str(antigravity_home)}
                    ],
                }
            )
        ), "agy keeps its sign-in in the keyring, so only the default account exists"

        configured_home = root / "configured-home"
        configured = helper.discover_accounts(
            {
                "homeDir": str(home),
                "includeDefaults": False,
                "accounts": [
                    {
                        "id": "claude-work",
                        "provider": "claude",
                        "label": "Work",
                        "homeDir": str(configured_home),
                    },
                    {
                        "id": "codex-rani-copy",
                        "provider": "codex",
                        "label": "Duplicate",
                        "configDir": str(codex_shadow),
                    },
                ],
                "shadowRoot": str(shadow),
            }
        )
        assert any(
            account["id"] == "claude-work"
            and account["configDir"] == str(configured_home / ".claude")
            for account in configured
        )
        assert (
            sum(
                account["provider"] == "codex"
                and account["configDir"] == str(codex_shadow)
                for account in configured
            )
            == 1
        )

        token = "fixture-secret-token"
        claude_dir = root / "claude-profile"
        claude_dir.mkdir()
        (claude_dir / ".credentials.json").write_text(
            json.dumps(
                {
                    "claudeAiOauth": {
                        "accessToken": token,
                        "expiresAt": 4_102_444_800_000,
                        "rateLimitTier": "default_claude_max_20x",
                    }
                }
            )
        )
        captured_headers: dict[str, str] = {}

        def fake_urlopen(request: Any, timeout: int = 0) -> FakeResponse:
            captured_headers.update(dict(request.header_items()))
            assert timeout == 12
            return FakeResponse(
                {
                    "five_hour": {
                        "utilization": 1.0,
                        "resets_at": "2030-01-02T03:04:05Z",
                    },
                    "seven_day": {
                        "utilization": 37,
                        "resets_at": "2030-01-08T03:04:05Z",
                    },
                    "limits": [
                        {
                            "kind": "weekly_scoped",
                            "percent": 62,
                            "resets_at": "2030-01-08T03:04:05Z",
                            "scope": {"model": {"display_name": "Opus"}},
                        }
                    ],
                }
            )

        original_open_usage_request = helper._open_usage_request
        helper._open_usage_request = fake_urlopen
        try:
            claude_result = helper._collect_claude(
                helper._account("claude", "Fixture", claude_dir, "configured")
            )
        finally:
            helper._open_usage_request = original_open_usage_request
        assert captured_headers["Authorization"] == f"Bearer {token}"
        assert token not in json.dumps(claude_result)
        assert claude_result["plan"] == "Max 20x"
        assert [window["used"] for window in claude_result["windows"]] == [
            0.01,
            0.37,
            0.62,
        ]
        assert claude_result["windows"][2]["label"] == "Opus Weekly"

        low_usage = helper._claude_windows(
            {
                "five_hour": {"utilization": 0.5},
                "seven_day": {"utilization": 0.8},
            }
        )
        assert [window["used"] for window in low_usage] == [0.005, 0.008]

        redirected_headers: list[str] = []

        class RedirectTarget(BaseHTTPRequestHandler):
            def do_GET(self) -> None:
                redirected_headers.append(self.headers.get("Authorization", ""))
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(b"{}")

            def log_message(self, format: str, *args: Any) -> None:
                return None

        target = ThreadingHTTPServer(("127.0.0.1", 0), RedirectTarget)
        target_thread = threading.Thread(target=target.serve_forever, daemon=True)
        target_thread.start()

        class RedirectSource(BaseHTTPRequestHandler):
            def do_GET(self) -> None:
                self.send_response(302)
                self.send_header(
                    "Location",
                    f"http://127.0.0.1:{target.server_address[1]}/capture",
                )
                self.end_headers()

            def log_message(self, format: str, *args: Any) -> None:
                return None

        source = ThreadingHTTPServer(("127.0.0.1", 0), RedirectSource)
        source_thread = threading.Thread(target=source.serve_forever, daemon=True)
        source_thread.start()
        original_endpoint = helper.ANTHROPIC_USAGE_ENDPOINT
        helper.ANTHROPIC_USAGE_ENDPOINT = (
            f"http://127.0.0.1:{source.server_address[1]}/usage"
        )
        try:
            redirected_result = helper._collect_claude(
                helper._account("claude", "Fixture", claude_dir, "configured")
            )
        finally:
            helper.ANTHROPIC_USAGE_ENDPOINT = original_endpoint
            source.shutdown()
            target.shutdown()
            source.server_close()
            target.server_close()
            source_thread.join()
            target_thread.join()
        assert redirected_result["status"] == "error"
        assert redirected_result["statusText"] == "Usage request failed (302)"
        assert redirected_headers == []

        invalid_dir = root / "invalid-claude-profile"
        invalid_dir.mkdir()
        (invalid_dir / ".credentials.json").write_text("[]")
        invalid_result = helper._collect_claude(
            helper._account("claude", "Invalid", invalid_dir, "configured")
        )
        assert invalid_result["status"] == "error"
        assert invalid_result["statusText"] == "Credentials are invalid"

        primary = helper._codex_window(
            "primary",
            {
                "usedPercent": 42,
                "windowDurationMins": 300,
                "resetsAt": 1_893_456_000,
            },
        )
        assert primary == {
            "id": "primary",
            "label": "5 hour",
            "used": 0.42,
            "resetsAt": "2030-01-01T00:00:00+00:00",
        }
        assert helper._humanize_plan("proLite") == "Pro Lite"
        assert helper._humanize_plan("prolite") == "Pro Lite"
        assert helper._humanize_plan("chatgpt_team") == "ChatGPT Team"
        assert helper._normalize_reset(1_893_456_000.0) == "2030-01-01T00:00:00+00:00"

        fake_codex = root / "fake-codex"
        fake_codex.write_text(
            """#!/usr/bin/env python3
import json
import os
import sys
from pathlib import Path

if sys.argv[1:] != ["app-server"]:
    raise SystemExit(2)
probe_home = Path(os.environ["CODEX_HOME"])
if not (probe_home / "auth.json").is_file():
    raise SystemExit(3)
auth = json.loads((probe_home / "auth.json").read_text())
if auth["tokens"]["refresh_token"] != "":
    raise SystemExit(4)
if os.environ.get("CODEX_REFRESH_TOKEN_URL_OVERRIDE") != "http://127.0.0.1:0/token":
    raise SystemExit(5)
if "127.0.0.1" not in os.environ.get("NO_PROXY", "").split(","):
    raise SystemExit(6)
if "127.0.0.1" not in os.environ.get("no_proxy", "").split(","):
    raise SystemExit(7)
if (probe_home / "auth.json").stat().st_mode & 0o777 != 0o600:
    raise SystemExit(8)
(probe_home / "app-server-created").write_text("probe state")
for line in sys.stdin:
    request = json.loads(line)
    request_id = request.get("id")
    method = request.get("method")
    if request_id is None:
        continue
    if method == "initialize":
        response = {"id": request_id, "result": {}}
    elif method == "account/read":
        response = {
            "id": request_id,
            "result": {"account": {"email": "fixture@example.test"}},
        }
    elif os.environ.get("STILLSUIT_TEST_CODEX_RPC_ERROR") == "1":
        response = {"id": request_id, "error": {"code": -1, "message": "fixture"}}
    else:
        response = {
            "id": request_id,
            "result": {
                "rateLimits": {
                    "planType": "proLite",
                    "primary": {
                        "usedPercent": 12,
                        "windowDurationMins": 300,
                    },
                }
            },
        }
    print(json.dumps(response), flush=True)
"""
        )
        fake_codex.chmod(0o755)
        codex_dir = root / "codex-profile"
        codex_dir.mkdir()
        auth_contents = json.dumps(
            {
                "auth_mode": "chatgpt",
                "tokens": {
                    "access_token": "near-expiry-access",
                    "account_id": "fixture-account",
                    "id_token": "fixture-id",
                    "refresh_token": "must-not-leave-source",
                },
                "last_refresh": "2000-01-01T00:00:00Z",
            }
        )
        (codex_dir / "auth.json").write_text(auth_contents)
        helper.shutil.which = lambda name: str(fake_codex) if name == "codex" else None
        try:
            codex_result = helper._collect_codex(
                helper._account("codex", "Fixture", codex_dir, "configured")
            )
            os.environ["STILLSUIT_TEST_CODEX_RPC_ERROR"] = "1"
            rpc_error_result = helper._collect_codex(
                helper._account("codex", "Fixture", codex_dir, "configured")
            )
        finally:
            os.environ.pop("STILLSUIT_TEST_CODEX_RPC_ERROR", None)
            helper.shutil.which = original_which
        assert codex_result["status"] == "ready"
        assert codex_result["plan"] == "Pro Lite"
        assert codex_result["windows"][0]["used"] == 0.12
        assert rpc_error_result["status"] == "error"
        assert rpc_error_result["statusText"] == "Codex usage is unavailable"
        assert [path.name for path in codex_dir.iterdir()] == ["auth.json"]
        assert (codex_dir / "auth.json").read_text() == auth_contents

        agy_report = {
            "groups": [
                {
                    "name": "Gemini Models",
                    "buckets": [
                        {
                            "id": "gemini-weekly",
                            "name": "Weekly Limit Remaining",
                            "window": "weekly",
                            "remaining_fraction": 0.75,
                            "reset_time": "2030-01-08T00:00:00Z",
                        },
                        {
                            "id": "gemini-5h",
                            "name": "Five Hour Limit Remaining",
                            "window": "5h",
                            "remaining_fraction": 0.5,
                            "reset_time": "2030-01-01T05:00:00Z",
                        },
                    ],
                },
                {
                    "name": "Claude and GPT models",
                    "buckets": [
                        {"id": "3p-weekly", "window": "weekly", "remaining_fraction": 1},
                        {"id": "3p-5h", "window": "5h", "remaining_fraction": 1},
                    ],
                },
                {
                    "displayName": "Gemini 4 Argon",
                    "buckets": [
                        {
                            "bucketId": "gemini-argon-wtu-weekly",
                            "displayName": "Gemini 4 Argon Weekly Limit",
                            "remaining": {"remainingFraction": 0.9},
                            "resetTime": "2030-01-08T00:00:00Z",
                        },
                        {"id": "argon-disabled", "disabled": True, "remaining_fraction": 0},
                        {"id": "argon-unknown", "window": "5h"},
                    ],
                },
            ]
        }
        agy_windows = helper._antigravity_windows(agy_report)
        assert [window["label"] for window in agy_windows] == [
            "Gemini 5 hour",
            "Gemini Weekly",
            "Gemini 4 Argon Weekly",
        ], "unused families are hidden; disabled and unknown buckets are skipped"
        assert [window["used"] for window in agy_windows] == [0.5, 0.25, 0.09999999999999998]
        assert agy_windows[0]["id"] == "antigravity-gemini-5h"
        assert agy_windows[1]["resetsAt"] == "2030-01-08T00:00:00+00:00"
        untouched = helper._antigravity_windows({"groups": agy_report["groups"][1:2]})
        assert [window["label"] for window in untouched] == [
            "Claude + GPT 5 hour",
            "Claude + GPT Weekly",
        ], "every family stays visible when none has been used"
        assert helper._antigravity_windows({"groups": "invalid"}) == []

        agy_success = json.dumps(
            {
                "conversation_id": "",
                "status": "SUCCESS",
                "command": {"name": "usage", "data": agy_report},
            }
        )
        fake_agy = root / "fake-agy"
        fake_agy.write_text(
            f"""#!/usr/bin/env python3
import os
import subprocess
import sys
import time
from pathlib import Path

mode = os.environ.get("STILLSUIT_TEST_AGY", "success")
if sys.argv[1:] == ["--version"]:
    Path(os.environ["STILLSUIT_TEST_AGY_COUNT"]).open("a").write("v")
    print({{"old": "1.1.10", "odd": "nightly"}}.get(mode, "1.5.12"))
    raise SystemExit(0)
args = sys.argv[1:]
expected = ["-p", "/usage", "--output-format", "json", "--print-timeout", "25s", "--log-file"]
if args[:-1] != expected:
    raise SystemExit(2)
probe = Path.cwd()
if Path(args[-1]).parent != probe or probe.stat().st_mode & 0o777 != 0o700:
    raise SystemExit(3)
if os.environ.get("AGY_CLI_DISABLE_AUTO_UPDATE") != "true":
    raise SystemExit(4)
if subprocess.run(["xdg-open", "https://example.test"]).returncode == 0:
    raise SystemExit(5)
if subprocess.run([os.environ["BROWSER"], "https://example.test"]).returncode == 0:
    raise SystemExit(6)
if sys.stdin.read() != "":
    raise SystemExit(7)
Path(args[-1]).write_text("agy log")
print("You are currently not signed in", file=sys.stderr, flush=True)
if mode == "refreshing":
    time.sleep(1)
    print({agy_success!r})
elif mode == "signed-out":
    print("Authentication required. Please visit the URL to log in:", file=sys.stderr, flush=True)
    print("  https://accounts.example.test/auth?secret-state", file=sys.stderr, flush=True)
    time.sleep(60)
elif mode == "error":
    print('{{"status":"ERROR","error":"quota service unavailable"}}')
else:
    print({agy_success!r})
"""
        )
        fake_agy.chmod(0o755)
        version_count = root / "agy-version-count"
        os.environ["STILLSUIT_TEST_AGY_COUNT"] = str(version_count)
        agy_account = helper._account("antigravity", "Default", root, "default")

        def collect_agy(mode: str) -> dict[str, Any]:
            os.environ["STILLSUIT_TEST_AGY"] = mode
            return helper._collect_antigravity(agy_account)

        helper.shutil.which = lambda name: str(fake_agy) if name == "agy" else None
        try:
            agy_result = collect_agy("success")
            assert collect_agy("success")["status"] == "ready"
            assert version_count.read_text() == "v", "the agy version is cached per binary"
            assert collect_agy("refreshing")["status"] == "ready", (
                "a transient not-signed-in notice does not stop a refreshing login"
            )
            started = time.monotonic()
            agy_signed_out = collect_agy("signed-out")
            signed_out_seconds = time.monotonic() - started
            marker = root / helper.ANTIGRAVITY_KEYRING_MARKER
            marker.parent.mkdir(parents=True, exist_ok=True)
            marker.write_text("2030-01-01T00:00:00Z")
            agy_keyring_skipped = collect_agy("signed-out")
            marker.unlink()
            original_busctl = helper._busctl_user
            version_count.write_text("")
            helper._agy_versions.clear()
            bus_answers: dict[str, str | None] = {}
            bus_calls: list[tuple[str, ...]] = []

            def fake_busctl(*arguments: str) -> str | None:
                bus_calls.append(arguments)
                return bus_answers.get(arguments[4])

            helper._busctl_user = fake_busctl
            locked_item = '"/org/freedesktop/secrets/collection/login/1"'
            try:
                bus_answers.update(NameHasOwner="b false")
                agy_no_keyring = collect_agy("success")
                bus_answers.update(
                    NameHasOwner="b true", SearchItems=f"aoao 0 1 {locked_item}"
                )
                agy_locked_keyring = collect_agy("success")
                waiting_version_calls = version_count.read_text()
                bus_answers.update(SearchItems=f"aoao 1 {locked_item} 0")
                agy_unlocked_keyring = collect_agy("success")
                bus_answers.update(SearchItems="aoao 0 0")
                agy_empty_keyring = collect_agy("success")
                bus_answers.update(SearchItems="unparseable")
                agy_odd_keyring_reply = collect_agy("success")
                bus_answers.clear()
                agy_no_bus = collect_agy("success")
            finally:
                helper._busctl_user = original_busctl
            agy_error = collect_agy("error")
            helper._agy_versions.clear()
            agy_old = collect_agy("old")
            helper._agy_versions.clear()
            agy_odd = collect_agy("odd")
            helper._agy_versions.clear()
        finally:
            os.environ.pop("STILLSUIT_TEST_AGY", None)
            os.environ.pop("STILLSUIT_TEST_AGY_COUNT", None)
            helper.shutil.which = original_which
        assert agy_result["status"] == "ready", agy_result
        assert agy_result["windows"] == agy_windows
        assert agy_result["identity"] == "" and agy_result["plan"] == ""
        assert agy_signed_out["status"] == "signed-out"
        assert agy_signed_out["statusText"] == "Run agy to sign in"
        assert signed_out_seconds < 5, "a sign-in prompt stops the probe at once"
        assert "secret-state" not in json.dumps(agy_signed_out)
        assert agy_keyring_skipped["status"] == "signed-out"
        assert agy_keyring_skipped["statusText"] == "agy is skipping the keyring", (
            "agy's keyring-unavailable marker is reported instead of a plain sign-out"
        )
        for waiting in (agy_no_keyring, agy_locked_keyring):
            assert waiting["status"] == "unavailable", waiting
            assert waiting["statusText"] == "Waiting for the keyring"
        assert waiting_version_calls == "", (
            "agy is not started while the keyring is absent or locked"
        )
        assert agy_unlocked_keyring["status"] == "ready", agy_unlocked_keyring
        assert agy_empty_keyring["status"] == "ready", (
            "a keyring with no locked items does not block the probe"
        )
        assert agy_odd_keyring_reply["status"] == "ready", (
            "an unreadable SearchItems reply does not block the probe"
        )
        assert all(call[0] == "call" for call in bus_calls), (
            "the keyring probe reads no D-Bus properties; see bin/AGENTS.md"
        )
        assert agy_no_bus["status"] == "ready", "an unreachable bus does not block the probe"
        assert agy_error["status"] == "error"
        assert agy_error["statusText"] == "Antigravity usage request failed"
        assert helper.FAILURE_KEY in agy_error
        assert agy_old["statusText"] == "Update agy to show usage"
        assert agy_odd["statusText"] == "Unrecognized agy version"
        assert not any(
            path.name.startswith("stillsuit-agy-")
            for path in Path(os.environ["XDG_RUNTIME_DIR"]).iterdir()
        ), "probe directories are removed"
        helper.shutil.which = lambda name: None
        try:
            missing_agy = helper._collect_antigravity(agy_account)
        finally:
            helper.shutil.which = original_which
        assert missing_agy["statusText"] == "Antigravity CLI is not installed"

        assert helper._retry_after_seconds("120") == 120
        assert helper._retry_after_seconds(" 0 ") == 0
        assert helper._retry_after_seconds("") is None
        assert helper._retry_after_seconds(None) is None
        assert helper._retry_after_seconds("soon") is None
        assert helper._retry_after_seconds("-5") is None
        future = helper._utc_now() + helper.dt.timedelta(minutes=10)
        until_future = helper._retry_after_seconds(email.utils.format_datetime(future, usegmt=True))
        assert until_future is not None and 590 <= until_future <= 600
        assert helper._retry_after_seconds("Wed, 21 Oct 2015 07:28:00 GMT") == 0
        assert helper._retry_after_seconds("172800") == 172800
        assert helper._retry_after_seconds("9" * 400) == float("inf")
        assert helper._retry_at(float("inf")).startswith("9999-12-31")

        clock = [1000.0]
        responses: list[Any] = []
        requests: list[str] = []

        def scripted_urlopen(request: Any, timeout: int = 0) -> FakeResponse:
            requests.append(request.full_url)
            response = responses.pop(0)
            if isinstance(response, BaseException):
                raise response
            return FakeResponse(response)

        def rate_limited(retry_after: str | None = None) -> urllib.error.HTTPError:
            headers = http.client.HTTPMessage()
            if retry_after is not None:
                headers["Retry-After"] = retry_after
            return urllib.error.HTTPError(
                helper.ANTHROPIC_USAGE_ENDPOINT, 429, "Too Many Requests", headers, None
            )

        usage = {"seven_day": {"utilization": 40, "resets_at": "2030-01-08T03:04:05Z"}}
        claude_account = helper._account("claude", "Default", claude_dir, "default")
        original_time = helper.time
        helper.time = SimpleNamespace(monotonic=lambda: clock[0], time=time.time)
        helper._open_usage_request = scripted_urlopen
        helper._account_states.clear()
        try:
            responses.append(usage)
            fresh = helper._collect_account(claude_account, False)
            assert fresh["status"] == "ready" and fresh["stale"] is False
            assert helper.FAILURE_KEY not in fresh

            clock[0] += 60
            assert helper._collect_account(claude_account, False) is fresh
            assert len(requests) == 1, "panel opens within the cache window reuse the result"

            clock[0] += helper.CACHE_SECONDS
            responses.append(rate_limited())
            stale = helper._collect_account(claude_account, False)
            assert len(requests) == 2
            assert stale["status"] == "ready" and stale["stale"] is True
            assert stale["staleReason"] == "Rate limited"
            assert stale["windows"] == fresh["windows"]
            assert stale["fetchedAt"] == fresh["fetchedAt"]
            assert stale["retryAt"] != ""
            assert helper.FAILURE_KEY not in stale
            state = next(iter(helper._account_states.values()))
            assert state.backoff_seconds == helper.RATE_LIMIT_BACKOFF_SECONDS

            clock[0] += helper.CACHE_SECONDS + 1
            assert helper._collect_account(claude_account, False) is stale
            assert len(requests) == 2, "exponential backoff skips the network"

            responses.append(rate_limited())
            assert helper._collect_account(claude_account, True)["stale"] is True
            assert len(requests) == 3, "a forced refresh bypasses exponential backoff"
            assert state.backoff_seconds == 2 * helper.RATE_LIMIT_BACKOFF_SECONDS

            for _ in range(5):
                responses.append(rate_limited())
                helper._collect_account(claude_account, True)
            assert state.backoff_seconds == helper.MAX_RATE_LIMIT_BACKOFF_SECONDS

            responses.append(rate_limited("900"))
            explicit = helper._collect_account(claude_account, True)
            assert explicit["stale"] is True
            requested = len(requests)
            clock[0] += 899
            assert helper._collect_account(claude_account, True) is explicit
            assert len(requests) == requested, "a forced refresh honours Retry-After"

            clock[0] += 2
            responses.append(rate_limited("172800"))
            two_days = helper._collect_account(claude_account, True)
            requested = len(requests)
            retry_at = helper.dt.datetime.fromisoformat(two_days["retryAt"])
            retry_in = (retry_at - helper._utc_now()).total_seconds()
            assert 172790 <= retry_in <= 172800, "a long Retry-After is not shortened"
            for elapsed in (86401, 172799 - 86401):
                clock[0] += elapsed
                assert helper._collect_account(claude_account, True) is two_days
            assert len(requests) == requested, "a forced refresh honours a 2-day Retry-After"

            clock[0] += 2
            responses.append(usage)
            recovered = helper._collect_account(claude_account, True)
            assert recovered["stale"] is False and recovered["retryAt"] == ""
            assert state.backoff_seconds == 0 and state.backoff_until == 0

            clock[0] += helper.CACHE_SECONDS
            responses.append(urllib.error.URLError("offline"))
            offline = helper._collect_account(claude_account, False)
            assert offline["status"] == "ready" and offline["stale"] is True
            assert offline["staleReason"] == "Claude usage is unreachable"
            assert offline["retryAt"] == "" and state.backoff_until == 0

            helper._account_states.clear()
            responses.append(rate_limited("60"))
            first_failure = helper._collect_account(claude_account, False)
            assert first_failure["status"] == "error"
            assert first_failure["statusText"] == "Rate limited"
            assert first_failure["windows"] == [] and first_failure["stale"] is False
            assert first_failure["retryAt"] != ""
            assert responses == []
        finally:
            helper.time = original_time
            helper._open_usage_request = original_open_usage_request
            helper._account_states.clear()

        helper.shutil.which = lambda name: str(fake_codex) if name == "codex" else None
        codex_account = helper._account("codex", "Default", codex_dir, "default")
        try:
            codex_fresh = helper._collect_account(codex_account, True)
            os.environ["STILLSUIT_TEST_CODEX_RPC_ERROR"] = "1"
            codex_stale = helper._collect_account(codex_account, True)
        finally:
            os.environ.pop("STILLSUIT_TEST_CODEX_RPC_ERROR", None)
            helper.shutil.which = original_which
            helper._account_states.clear()
        assert codex_fresh["status"] == "ready" and codex_fresh["stale"] is False
        assert codex_stale["status"] == "ready" and codex_stale["stale"] is True
        assert codex_stale["staleReason"] == "Codex usage is unavailable"
        assert codex_stale["windows"] == codex_fresh["windows"]
        assert codex_stale["identity"] == "fixture@example.test"

        original_collect = helper._collect_account

        def fake_collect(account: dict[str, Any], force: bool) -> dict[str, Any]:
            result = helper._empty_result(account)
            result.update(
                status="ready",
                statusText="",
                windows=[{"id": "primary", "label": "Limit", "used": 0.73}],
            )
            return result

        helper._collect_account = fake_collect
        helper.shutil.which = lambda name: None
        try:
            snapshot = helper.collect_snapshot(
                {"homeDir": str(home), "includeDefaults": True}
            )
        finally:
            helper._collect_account = original_collect
            helper.shutil.which = original_which
        assert snapshot["summary"] == {
            "accountCount": 2,
            "readyCount": 2,
            "maxUsed": 0.73,
        }
        assert [account["provider"] for account in snapshot["accounts"]] == [
            "codex",
            "claude",
        ]
        assert helper._dispatch([])["operation"] == "error"

    print("agent usage helper tests ok")


if __name__ == "__main__":
    main()
