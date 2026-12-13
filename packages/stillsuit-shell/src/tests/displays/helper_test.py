from __future__ import annotations

import contextlib
import importlib.machinery
import io
import json
from pathlib import Path
from types import ModuleType


def load_helper() -> ModuleType:
    path = Path(__file__).resolve().parents[3] / "bin" / "stillsuit-display"
    return importlib.machinery.SourceFileLoader("stillsuit_display", str(path)).load_module()


def main() -> None:
    helper = load_helper()
    laptop = (0, 0, 2256, 1504)
    cases = [
        ("right", (1920, 1080), [], (2256, 212)),
        ("left", (1920, 1080), [], (-1920, 212)),
        ("above", (3440, 1440), [], (-592, -1440)),
        ("below", (1920, 1080), [], (168, 1504)),
        ("right", (1920, 1080), [(2256, 0, 2560, 1440)], (4816, 212)),
        ("above", (1920, 1080), [(0, -1440, 3440, 1440)], (168, -2520)),
    ]
    for side, size, others, expected in cases:
        got = helper.placement(side, size, laptop, others)
        assert got == expected, (side, size, others, got)

    assert helper.side_of((2256, 0, 1920, 1080), laptop) == "right"
    assert helper.side_of((-1920, 0, 1920, 1080), laptop) == "left"
    assert helper.side_of((0, -1080, 1920, 1080), laptop) == "above"
    assert helper.side_of((0, 1504, 1920, 1080), laptop) == "below"
    assert helper.side_of((100, 100, 1920, 1080), laptop) == "overlap"

    assert helper.primary_name({"DP-1": {}, "eDP-1": {}, "HDMI-A-1": {}}) == "eDP-1"
    assert helper.primary_name({"HDMI-A-1": {}, "DP-1": {}}) == "DP-1"

    outputs = {
        "eDP-1": {"logical": None, "modes": [], "current_mode": None},
        "DP-3": {"make": "Dell", "model": "P2719H", "current_mode": 0,
                 "modes": [{"width": 1920, "height": 1080}],
                 "logical": {"x": 0, "y": 0, "width": 1920, "height": 1080}},
    }
    described = helper.describe(outputs, [], [])
    rows = {row["name"]: row for row in described["outputs"]}
    assert described["outputs"][0]["name"] == "eDP-1", "primary sorts first"
    assert rows["eDP-1"]["mode"] == "off" and rows["DP-3"]["mode"] == "only"
    assert rows["DP-3"]["label"] == "Dell P2719H" and rows["DP-3"]["resolution"] == "1920x1080"

    outputs["eDP-1"]["logical"] = {"x": 0, "y": 0, "width": 2256, "height": 1504}
    outputs["DP-3"]["logical"]["x"] = 2256
    windows = [{"id": 4, "app_id": helper.MIRROR_APP_ID, "workspace_id": 7}]
    workspaces = [{"id": 7, "output": "DP-3"}]
    assert not helper.mirror_target(windows, workspaces)
    windows[0]["title"] = helper.MIRROR_TITLE
    described = helper.describe(outputs, windows, workspaces)
    rows = {row["name"]: row for row in described["outputs"]}
    assert described["mirror"] == {"active": True, "source": "eDP-1", "target": "DP-3"}
    assert rows["DP-3"]["mode"] == "mirror" and rows["DP-3"]["side"] == "right"
    two_externals = {
        "eDP-1": {"logical": None},
        "DP-3": {"logical": {"x": 0, "y": 0, "width": 1920, "height": 1080}},
        "HDMI-A-1": {"logical": {"x": 1920, "y": 0, "width": 1920, "height": 1080}},
    }
    rows = {row["name"]: row for row in helper.describe(two_externals, [], [])["outputs"]}
    assert rows["DP-3"]["mode"] == "extend" and rows["HDMI-A-1"]["mode"] == "extend"
    assert rows["DP-3"]["side"] == "" and rows["eDP-1"]["mode"] == "off"

    original = helper._run
    calls: list[list[str]] = []

    def run(command: list[str], **kwargs: object) -> str:
        calls.append(command)
        return json.dumps(two_externals if command[-1] == "outputs" else [])

    helper._run = run
    try:
        helper.position(two_externals, "HDMI-A-1", "DP-3", "left")
    finally:
        helper._run = original
    assert [c for c in calls if c[2] != "--json"] == [
        ["niri", "msg", "output", "HDMI-A-1", "position", "set", "--", "-1920", "0"]
    ]

    for request in (["move", "DP-3", "eDP-1", "above"], ["move", "eDP-1", "eDP-1", "below"],
                    ["extend", "DP-3", "sideways"], ["only", "../x"], ["mirror", "eDP-1"],
                    ["bogus"], ["laptop", "extra"]):
        assert refused(helper, request), request
    print("displays helper ok")


def refused(helper: ModuleType, request: list[str]) -> bool:
    outputs = {"eDP-1": {"logical": {"x": 0, "y": 0, "width": 2256, "height": 1504}},
               "DP-3": {"logical": None}}
    calls: list[list[str]] = []

    def run(command: list[str], *, check: bool = True, timeout: int = 10) -> str:
        calls.append(command)
        if command[:3] == ["niri", "msg", "--json"]:
            return json.dumps(outputs if command[3] == "outputs" else [])
        raise AssertionError(f"refused request ran {command}")

    original = helper._run
    helper._run = run
    try:
        with contextlib.redirect_stdout(io.StringIO()) as stdout:
            code = helper.main(["stillsuit-display", *request])
    finally:
        helper._run = original
    mutating = [c for c in calls if c[:3] != ["niri", "msg", "--json"]]
    return code != 0 and "error" in json.loads(stdout.getvalue()) and not mutating


if __name__ == "__main__":
    main()
