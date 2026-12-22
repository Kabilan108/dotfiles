#!/usr/bin/env python3
import json
import os
import sys
import time
from pathlib import Path

AOC_PROFILES = {
    "day": {"temperature": "user", "brightness": 72, "contrast": 50},
    "evening": {"temperature": "warm", "brightness": 36, "contrast": 50},
    "night": {"temperature": "warm", "brightness": 12, "contrast": 45},
}


def dell(identity: str, model: str, connector: str, day: int, evening: int) -> dict:
    return {
        "id": identity,
        "monitor": model,
        "connector": connector,
        "modes": [],
        "temperature": None,
        "brightness": day,
        "contrast": 75,
        "profiles": {
            "day": {"brightness": day, "contrast": 75},
            "evening": {"brightness": evening, "contrast": 75},
            "night": {"brightness": 2, "contrast": 70},
        },
    }


def initial() -> list[dict]:
    if os.environ["PICTURE_SCENARIO"] == "dells":
        return [
            dell("RIGHT", "Dell S2721H", "DP-11", 15, 8),
            dell("LEFT", "Dell S2721HN", "DP-13", 25, 15),
        ]
    return [
        {
            "id": "AOC",
            "monitor": "AOC CU34G2XP",
            "connector": "DP-1",
            "modes": ["user", "warm", "srgb"],
            "profiles": AOC_PROFILES,
            **AOC_PROFILES["evening"],
        }
    ]


def change(monitor: dict, action: str, value: str) -> None:
    if action == "apply":
        monitor.update(monitor["profiles"][value])
    elif action == "save":
        keys = monitor["profiles"][value]
        monitor["profiles"][value] = {key: monitor[key] for key in keys}
    elif action == "temp":
        monitor["temperature"] = value
    elif action in ("brightness", "contrast"):
        monitor[action] = int(value)
    else:
        sys.exit("Monitor disconnected")


def main() -> None:
    path = Path(os.environ["XDG_STATE_HOME"]) / "picture.json"
    words = sys.argv[1:]
    assert words.pop(0) == "--json"
    chosen = []
    while words[0] == "--monitor":
        chosen.append(words[1])
        words = words[2:]
    assert words.pop(0) == "picture"
    time.sleep(0.12)
    monitors = json.loads(path.read_text()) if path.exists() else initial()
    by_id = {monitor["id"]: monitor for monitor in monitors}
    if words:
        action, *values = words
        if action in ("brightness", "contrast"):
            assert not chosen
            levels = dict(value.split("=") for value in values)
        else:
            levels = {identity: values[0] for identity in chosen}
        touched = [by_id[identity] for identity in levels]
        for monitor in touched:
            change(monitor, action, levels[monitor["id"]])
    else:
        assert not chosen
        touched = monitors
    for monitor in monitors:
        monitor["brightness_locked"] = monitor["temperature"] == "srgb"
    path.write_text(json.dumps(monitors))
    failing = words[:1] == ["contrast"]
    failures = [
        {
            "id": monitor["id"],
            "monitor": monitor["monitor"],
            "connector": monitor["connector"],
            "error": "no reply",
        }
        for monitor in touched
        if failing and monitor["id"] == "LEFT"
    ]
    lost = {failure["id"] for failure in failures}
    report = [monitor for monitor in touched if monitor["id"] not in lost]
    if not report:
        sys.exit("Monitor disconnected")
    print(json.dumps({"monitors": report, "failures": failures}))


if __name__ == "__main__":
    main()
