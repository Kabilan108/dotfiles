---
name: agent-phone
description: Use only when Tony explicitly asks for the agent phone (Galaxy S10+) or its camera.
metadata:
  fleet-hosts: sietch
---

# Agent phone

Use the spare Galaxy from sietch. For Android app work on Tony's Pixel, use
`android-apps`.

Keep Wi-Fi and Tailscale on. Never use T3's network toggle. Losing either
connection cuts off all remote access until Tony fixes the phone by hand.
Keep accounts and secrets off the phone because it has no screen lock.

## Photos and clips

The camera sees Tony's home. Capture only what he asks for. Keep the files
on sietch in a private temporary directory. Delete them when you're done
unless Tony wants to keep them.

`phone-cam snap` takes a photo. `phone-cam clip SECONDS` records silent video.
Both print the saved path. Check the first capture for framing and light
before relying on it. See `phone-cam --help` for lens, light and orientation
options. Ask Tony to move the phone if the subject is still out of frame.

## Screen, apps and live viewing

Find the physical Galaxy on sietch with T3's `device_list`. Call `device_open`
with its `hostId` and its `id` as `deviceId`. Use the returned `agent-device`
command to open apps, read the screen and tap.

For live viewing, append `open org.lineageos.aperture` to that command. Check
that the viewfinder appears in T3's Device panel. When Tony is done watching,
close the app to release the camera before using `phone-cam`.

Finish with `device_close`, leaving `shutdown` off. If the screen freezes,
close the panel session immediately and tell Tony.

## When the task needs root

Rooted debugging is off by default. Select the Galaxy by its ADB serial so
the command targets the right phone even if the Pixel is also connected.

```sh
serial=$(jq -er '.devices["galaxy-s10"].ip | strings + ":5555"' ~/.config/fleet/fleet.json)
```

1. Through the screen, turn on **Settings → System → Developer options →
   Rooted debugging**. Run `adb -s "$serial" root`.
2. After ADB reconnects, check that `adb -s "$serial" shell id -u` prints
   `0` before doing the work.
3. When finished, run `adb -s "$serial" unroot`. After reconnecting, turn
   Rooted debugging off and verify that the same check returns a nonzero
   UID. Tell Tony what changed and whether cleanup succeeded.

## When it is unreachable

Read the latest state change with
`journalctl --user -u agent-phone-connect.service -n 20`.

- For `waiting for approval on the phone`, ask Tony to connect the phone to
  any computer by USB. Android closes the prompt at once without that cable.
  Then run `adb disconnect` and `adb connect` with the phone's `<ip>:5555`,
  and ask him to tick **Always allow from this computer** and tap **Allow**.
- For `disconnected`, the last reconnect attempt failed. The service tries
  again about every 30 seconds. If the phone stays offline for two minutes,
  ask Tony to check power, Wi-Fi and Tailscale.
