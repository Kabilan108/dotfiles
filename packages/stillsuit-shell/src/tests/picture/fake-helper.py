#!/usr/bin/env python3
import json
import os
import sys
import time
from pathlib import Path


def main() -> None:
    path = Path(os.environ["XDG_STATE_HOME"]) / "picture.json"
    assert sys.argv[1:3] == ["--json", "picture"]
    time.sleep(0.12)
    profiles = {
        "day": {"temperature": "user", "brightness": 72, "contrast": 50},
        "evening": {"temperature": "warm", "brightness": 36, "contrast": 50},
        "night": {"temperature": "warm", "brightness": 12, "contrast": 45},
    }
    data = json.loads(path.read_text()) if path.exists() else {
        "monitor": "AOC CU34G2XP",
        "profiles": profiles,
        "modes": ["user", "warm", "srgb"],
        **profiles["evening"],
    }
    if len(sys.argv) > 3:
        action, value = sys.argv[3:]
        if action == "apply":
            data.update(data["profiles"][value])
        elif action == "save":
            data["profiles"][value] = {k: data[k] for k in profiles["day"]}
        elif action == "temp":
            data["temperature"] = value
        elif action in ("brightness", "contrast"):
            data[action] = int(value)
        else:
            sys.exit("Monitor disconnected")
    data["brightness_locked"] = data["temperature"] == "srgb"
    path.write_text(json.dumps(data))
    print(json.dumps(data))


if __name__ == "__main__":
    main()
