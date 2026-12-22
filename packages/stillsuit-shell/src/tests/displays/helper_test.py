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


def load_fake() -> ModuleType:
    path = Path(__file__).resolve().parent / "fake-helper.py"
    return importlib.machinery.SourceFileLoader("displays_fake_helper", str(path)).load_module()


def output(x: int | None, y: int, width: int, height: int) -> dict:
    return {"current_mode": 0, "modes": [{"width": width, "height": height}],
            "logical": None if x is None else {"x": x, "y": y, "width": width, "height": height}}


def three_displays() -> dict:
    return {
        "outputs": {
            "eDP-1": output(0, 0, 2256, 1504),
            "DP-11": output(168, -1080, 1920, 1080),
            "DP-13": output(2256, 212, 1920, 1080),
        },
        "windows": [],
        "workspaces": [],
    }


def simulate(helper: ModuleType, state: dict, request: list[str], ignore: str = "",
             stuck_on: str = "", drift: dict[str, list[int]] | None = None
             ) -> tuple[int, dict, list[list[str]]]:
    fake = load_fake()
    calls: list[list[str]] = []

    def run(command: list[str], *, check: bool = True, timeout: int = 10) -> str:
        calls.append(command)
        if command[:3] == ["niri", "msg", "--json"]:
            return json.dumps(state[command[3]])
        if command[:3] == ["niri", "msg", "output"]:
            name, action = command[3], command[4]
            target = state["outputs"][name]
            if action == "on" and target["logical"] is None:
                mode = target["modes"][0]
                target["logical"] = {"x": 0, "y": -mode["height"],
                                     "width": mode["width"], "height": mode["height"]}
            elif action == "off" and name != stuck_on:
                target["logical"] = None
                for moved, spot in (drift or {}).items():
                    state["outputs"][moved]["logical"]["x"], state["outputs"][moved]["logical"]["y"] = spot
                    state.get("configured", {}).pop(moved, None)
            elif action == "position" and name != ignore:
                assert command[5:7] == ["set", "--"], command
                state.setdefault("configured", {})[name] = [int(command[7]), int(command[8])]
            fake.relayout(state)
        return ""

    original, sleep = helper._run, helper.time.sleep
    helper._run, helper.time.sleep = run, (lambda seconds: None)
    try:
        with contextlib.redirect_stdout(io.StringIO()) as stdout:
            code = helper.main(["stillsuit-display", *request])
    finally:
        helper._run, helper.time.sleep = original, sleep
    return code, json.loads(stdout.getvalue()), calls


def positions(payload: dict) -> dict[str, tuple[int, int]]:
    return {row["name"]: (row["x"], row["y"]) for row in payload["outputs"] if row["enabled"]}


def mutations(calls: list[list[str]]) -> list[list[str]]:
    return [c for c in calls if c[:3] != ["niri", "msg", "--json"]]


def check_arrange(helper: ModuleType) -> None:
    target = ["DP-13", "-792", "-1080", "DP-11", "1128", "-1080", "eDP-1", "0", "0"]
    code, payload, calls = simulate(helper, three_displays(), ["arrange", *target])
    assert code == 0, payload
    assert positions(payload) == {"DP-13": (-792, -1080), "DP-11": (1128, -1080), "eDP-1": (0, 0)}
    assert [c[3:] for c in mutations(calls)] == [
        ["DP-11", "position", "set", "--", "1128", "-1080"],
        ["DP-13", "position", "set", "--", "-792", "-1080"],
        ["eDP-1", "position", "set", "--", "0", "0"],
    ], "every output is set, negative coordinates after --"

    swapped = three_displays()
    swapped["outputs"]["DP-11"]["logical"].update(x=0, y=-1080)
    swapped["outputs"]["DP-13"]["logical"].update(x=1920, y=-1080)
    code, payload, _ = simulate(helper, swapped, [
        "arrange", "DP-11", "1920", "-1080", "DP-13", "0", "-1080", "eDP-1", "0", "0"])
    assert code == 0, payload
    assert positions(payload)["DP-13"] == (0, -1080), "a swap survives niri's interim placement"

    code, payload, calls = simulate(helper, three_displays(), ["arrange", *target], ignore="DP-13")
    assert code == 1 and "niri placed DP-13" in payload["error"], payload

    refusals = {
        "overlap": ["DP-13", "0", "-1080", "DP-11", "1000", "-1080", "eDP-1", "0", "0"],
        "unknown name": ["DP-13", "-792", "-1080", "DP-9", "1128", "-1080", "eDP-1", "0", "0"],
        "bad name": ["../x", "-792", "-1080", "DP-11", "1128", "-1080", "eDP-1", "0", "0"],
        "incomplete set": ["DP-13", "-792", "-1080", "eDP-1", "0", "0"],
        "duplicate": ["DP-13", "-792", "-1080", "DP-13", "1128", "-1080", "eDP-1", "0", "0"],
        "not an integer": ["DP-13", "-792.5", "-1080", "DP-11", "1128", "-1080", "eDP-1", "0", "0"],
        "plus sign": ["DP-13", "+5", "-1080", "DP-11", "1128", "-1080", "eDP-1", "0", "0"],
        "ragged": ["DP-13", "-792"],
        "empty": [],
    }
    for reason, args in refusals.items():
        code, payload, calls = simulate(helper, three_displays(), ["arrange", *args])
        assert code != 0 and "error" in payload, (reason, payload)
        assert not mutations(calls), (reason, calls)

    off = three_displays()
    off["outputs"]["DP-13"]["logical"] = None
    code, payload, calls = simulate(helper, off, ["arrange", *target])
    assert code != 0 and "DP-13" in payload["error"] and not mutations(calls), payload


def dells_above() -> dict:
    state = three_displays()
    state["outputs"]["DP-11"]["logical"].update(x=1128, y=-1080)
    state["outputs"]["DP-13"]["logical"].update(x=-792, y=-1080)
    state["configured"] = {"eDP-1": [0, 0], "DP-11": [1128, -1080], "DP-13": [-792, -1080]}
    return state


def check_primary_toggle(helper: ModuleType) -> None:
    dells = {"DP-11": (1128, -1080), "DP-13": (-792, -1080)}
    code, payload, calls = simulate(helper, dells_above(), ["primary-off"])
    assert code == 0, payload
    assert positions(payload) == dells, "the Dells stay on and in place"
    assert [c for c in mutations(calls) if c[0] == "niri"] == [
        ["niri", "msg", "output", "eDP-1", "off"]], calls
    assert any(c[:2] == ["systemctl", "--user"] and c[2] == "stop" for c in calls), \
        "an active mirror is stopped first"

    code, payload, calls = simulate(helper, dells_above(), ["primary-off"],
                                    drift={"DP-11": [-2712, -1080]})
    assert code == 0 and positions(payload) == dells, payload
    assert ["niri", "msg", "output", "DP-11", "position", "set", "--", "1128", "-1080"] in calls, \
        "an external niri moved is put back"

    code, payload, calls = simulate(helper, dells_above(), ["primary-off"], stuck_on="eDP-1")
    assert code == 1 and payload["error"] == "eDP-1 did not turn off", payload

    laptop_only = dells_above()
    laptop_only["outputs"]["DP-11"]["logical"] = None
    laptop_only["outputs"]["DP-13"]["logical"] = None
    code, payload, calls = simulate(helper, laptop_only, ["primary-off"])
    assert code == 1 and "eDP-1" in payload["error"] and not mutations(calls), \
        "never turn the last screen off"

    off = dells_above()
    off["outputs"]["eDP-1"]["logical"] = None
    code, payload, calls = simulate(helper, json.loads(json.dumps(off)), ["primary-off"])
    assert code == 0 and not mutations(calls), "already off"

    code, payload, calls = simulate(helper, off, ["primary-on"])
    assert code == 0, payload
    assert positions(payload) == {**dells, "eDP-1": (0, 0)}, "laptop back where niri places it"
    assert mutations(calls) == [["niri", "msg", "output", "eDP-1", "on"]], calls
    code, payload, calls = simulate(helper, dells_above(), ["primary-on"])
    assert code == 0 and not mutations(calls), "already on"

    for request in (["primary-off", "eDP-1"], ["primary-on", "now"]):
        code, payload, calls = simulate(helper, dells_above(), request)
        assert code == 2 and not mutations(calls), request


def check_extend(helper: ModuleType) -> None:
    state = three_displays()
    state["outputs"]["eDP-1"]["logical"] = None
    state["outputs"]["DP-11"]["logical"] = None
    state["configured"] = {"eDP-1": [0, 0], "DP-11": [1128, -1080], "DP-13": [-792, -1080]}
    code, payload, calls = simulate(helper, state, ["extend", "DP-11"])
    assert code == 0, payload
    assert positions(payload) == {"eDP-1": (0, 0), "DP-11": (1128, -1080), "DP-13": (-792, -1080)}, \
        "extend leaves niri's configured placement alone"
    assert [c[3:] for c in mutations(calls)] == [["eDP-1", "on"], ["DP-11", "on"]], calls
    code, payload, calls = simulate(helper, three_displays(), ["extend", "DP-11", "left"])
    assert code == 2 and not mutations(calls), "extend takes no side"


def main() -> None:
    helper = load_helper()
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
    assert rows["DP-3"]["mode"] == "mirror" and "side" not in rows["DP-3"]
    two_externals = {
        "eDP-1": {"logical": None},
        "DP-3": {"logical": {"x": 0, "y": 0, "width": 1920, "height": 1080}},
        "HDMI-A-1": {"logical": {"x": 1920, "y": 0, "width": 1920, "height": 1080}},
    }
    rows = {row["name"]: row for row in helper.describe(two_externals, [], [])["outputs"]}
    assert rows["DP-3"]["mode"] == "extend" and rows["HDMI-A-1"]["mode"] == "extend"
    assert rows["eDP-1"]["mode"] == "off"

    check_arrange(helper)
    check_extend(helper)
    check_primary_toggle(helper)

    for request in (["move", "DP-3", "eDP-1", "above"], ["extend", "DP-3", "above"],
                    ["extend", "eDP-1"], ["only", "../x"], ["mirror", "eDP-1"],
                    ["arrange", "eDP-1", "0", "0", "DP-3", "0", "-1080"],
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
