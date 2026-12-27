---
name: agent-phone
description: Use only when Tony explicitly asks for the agent phone, the Galaxy S10, or its camera. His own phone is the Pixel, which the android-apps skill covers.
metadata:
  fleet-hosts: sietch
---

# Agent phone

A spare Galaxy S10+ on LineageOS that Tony moves around by hand. It is
`galaxy-s10` in `~/.config/fleet/fleet.json`, and ADB reaches it at
`<ip>:5555`. sietch's `agent-phone-connect.service` keeps it connected.

The camera sees Tony's home. Capture only what his request needs, keep the
files on sietch, and delete them when the task ends unless he wants them.

## Camera

`phone-cam snap` takes a photo and `phone-cam clip SECONDS` records video; each
prints the saved path. `phone-cam --help` lists the lenses, the light and
`--landscape`.

Look at a first photo before relying on the camera. If the subject is out of
frame, dark or sideways, ask Tony to move the phone, or use `--light`,
another lens or `--landscape`.

When Tony wants to watch live, open the phone in T3's Device panel and launch
`org.lineageos.aperture`; the viewfinder shows in the panel. Close that app
before using `phone-cam`, because only one app can hold the camera.

## Screen and apps

Find the phone with `device_list`, open it with `device_open`, and drive it with
the `agent-device` command that returns. Finish with `device_close`, leaving
`shutdown` off.

- Keep Wi-Fi and Tailscale on. T3's network toggle and
  `agent-device settings wifi off` or `airplane on` cut every agent off until
  Tony fixes it by hand.
- Keep Tony's accounts and secrets off the phone. It has no screen lock.
- If the screen freezes when the Device panel opens, close the device and tell
  Tony. Streaming froze an older Samsung.

## Root

ADB runs unprivileged. For a task that needs root, turn on **Settings → System →
Developer options → Rooted debugging** through the screen, run `adb root`,
and reconnect. Afterwards run `adb unroot`, turn the switch off and tell Tony
what you changed.

## When it is unreachable

`journalctl --user -u agent-phone-connect.service -n 20` shows the last state.

- `waiting for approval on the phone`: ask Tony to tick **Always allow from
  this computer** and tap **Allow**.
- `disconnected`: ask Tony to check that the phone is charged, on Wi-Fi and
  connected in the Tailscale app.
