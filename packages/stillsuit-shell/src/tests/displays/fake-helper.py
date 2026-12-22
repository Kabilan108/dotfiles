#!/usr/bin/env python3
"""Stand-in for stillsuit-display: runs the real helper's planning code
against a simulated niri whose state lives in DISPLAYS_FIXTURE_STATE."""

from __future__ import annotations

import importlib.machinery
import json
import os
import sys
from pathlib import Path

HELPER = Path(__file__).resolve().parents[3] / "bin" / "stillsuit-display"
STATE = Path(os.environ.get("DISPLAYS_FIXTURE_STATE", "/tmp/stillsuit-displays-fixture.json"))

INITIAL = {
    "outputs": {
        "eDP-1": {"make": "BOE", "model": "0x0BCA", "current_mode": 0,
                  "modes": [{"width": 2256, "height": 1504}],
                  "logical": {"x": 0, "y": 0, "width": 2256, "height": 1504}},
        "DP-3": {"make": "Dell Inc.", "model": "P2719H", "current_mode": 0,
                 "modes": [{"width": 1920, "height": 1080}],
                 "logical": {"x": 168, "y": -1080, "width": 1920, "height": 1080}},
    },
    "windows": [],
    "workspaces": [{"id": 1, "output": "eDP-1"}, {"id": 2, "output": "DP-3"}],
}


def load() -> dict:
    return json.loads(STATE.read_text()) if STATE.exists() else json.loads(json.dumps(INITIAL))


def overlaps(a: dict, b: dict) -> bool:
    return (a["x"] < b["x"] + b["width"] and b["x"] < a["x"] + a["width"]
            and a["y"] < b["y"] + b["height"] and b["y"] < a["y"] + a["height"])


def relayout(state: dict) -> None:
    """Place outputs the way niri does: configured positions in name order,
    and any output that would overlap one already placed to the right of them all."""
    configured = state.setdefault("configured", {})
    placed: list[dict] = []
    clashing: list[dict] = []
    for name in sorted(state["outputs"]):
        logical = state["outputs"][name]["logical"]
        if logical is None:
            continue
        if name in configured:
            logical["x"], logical["y"] = configured[name]
        if any(overlaps(logical, other) for other in placed):
            clashing.append(logical)
        else:
            placed.append(logical)
    for logical in clashing:
        logical["x"] = max((o["x"] + o["width"] for o in placed), default=0)
        logical["y"] = 0
        placed.append(logical)


def main() -> int:
    helper = importlib.machinery.SourceFileLoader("stillsuit_display", str(HELPER)).load_module()
    state = load()
    sizes = {name: (o["modes"][0]["width"], o["modes"][0]["height"])
             for name, o in state["outputs"].items()}

    request = sys.argv[1:]
    if request[:1] == ["fixture-fail-next"]:
        state["fail_next"] = request[1]
        STATE.write_text(json.dumps(state))
        return 0
    if request[:1] == ["fixture-plug"]:
        name, width, height, x, y = request[1], *map(int, request[2:6])
        state["outputs"][name] = {
            "make": "Dell Inc.", "model": "S2721H", "current_mode": 0,
            "modes": [{"width": width, "height": height}],
            "logical": {"x": x, "y": y, "width": width, "height": height}}
        state["workspaces"].append({"id": len(state["workspaces"]) + 1, "output": name})
        state.setdefault("configured", {})[name] = [x, y]
        STATE.write_text(json.dumps(state))
        return 0
    if request[:1] == ["fixture-ignore-position"]:
        state["ignore_position"] = request[1]
        STATE.write_text(json.dumps(state))
        return 0
    if request[:1] == ["fixture-move"]:
        state.setdefault("configured", {})[request[1]] = [int(request[2]), int(request[3])]
        relayout(state)
        STATE.write_text(json.dumps(state))
        return 0
    if request[:1] == ["fixture-unplug"]:
        del state["outputs"][request[1]]
        state["workspaces"] = [w for w in state["workspaces"] if w["output"] != request[1]]
        STATE.write_text(json.dumps(state))
        return 0

    def run(command: list[str], *, check: bool = True, timeout: int = 10) -> str:
        if command[0] == state.get("fail_next"):
            del state["fail_next"]
            raise helper.HelperError(f"fixture {command[0]} failure")
        if command[:3] == ["niri", "msg", "--json"]:
            return json.dumps(state[command[3]])
        if command[:3] == ["niri", "msg", "output"]:
            name, action = command[3], command[4]
            output = state["outputs"][name]
            if action == "off":
                output["logical"] = None
            elif action == "on" and output["logical"] is None:
                width, height = sizes[name]
                output["logical"] = {"x": 0, "y": -height, "width": width, "height": height}
            elif action == "position":
                assert command[6] == "--"
                if state.get("ignore_position") == name:
                    del state["ignore_position"]
                else:
                    state.setdefault("configured", {})[name] = [int(command[7]), int(command[8])]
            relayout(state)
        elif command[0] == "systemd-run":
            target = command[command.index("--fullscreen-output") + 1]
            workspace = next(w["id"] for w in state["workspaces"] if w["output"] == target)
            state["windows"] = [{"id": 99, "app_id": helper.MIRROR_APP_ID,
                                 "title": command[command.index("--title") + 1], "workspace_id": workspace}]
        elif command[:2] == ["systemctl", "--user"]:
            state["windows"] = []
        return ""

    helper._run = run
    helper.shutil.which = lambda name: "/fake/" + name
    helper.time.sleep = lambda seconds: None
    code = helper.main(["stillsuit-display", *request])
    STATE.write_text(json.dumps(state))
    return code


if __name__ == "__main__":
    sys.exit(main())
