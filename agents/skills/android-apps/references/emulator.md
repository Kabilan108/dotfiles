# Driving the emulator

For delegates verifying an app or recording a demo on sietch's emulator.

## Device tools

1. Run `avd ensure` in the app's Git worktree on sietch. It prints the name of
   a Pixel 9 with private storage. The same worktree keeps its apps and data.
   Give parallel agents separate worktrees so their devices and builds stay independent.
2. In T3 Code, find that exact name in `device_list` on the local host. Pass its
   current host and device IDs to `device_open`. Use the returned `agent-device`
   command for every launch, tap, text entry and screenshot.
3. For installs and port forwarding, use the serial returned after boot. It can
   change on restart. Outside T3, select the device with `adb -s <serial>`.
4. When done, stop servers you started and shut down your emulator with
   `device_close` and `shutdown=true`. Closing the panel alone leaves it running.

`avd list` shows managed devices. After removing worktrees, `avd prune` deletes
the devices marked orphaned, including their app data.

## Interaction tips

- Tap by coordinates from the rects in `snapshot -i --json`.
- `back` can exit the app. Close the keyboard with `keyboard dismiss`.
- `gesture pan` does not trigger system back. Swipe from the left edge
  instead: `adb shell input swipe 5 1200 500 1200 800`. An immersive screen
  needs two: the first only reveals the system bars.
- `press x y --count N --interval-ms M` sends tap bursts. The real gap is a
  little over M; read it from `adb shell dumpsys input`.
- A cold boot can show "System UI isn't responding". `alert dismiss` clears it.
- `settings airplane on|off` toggles airplane mode for offline checks.

## Recording a demo

1. Record one segment per flow: `record start --scope device`, drive the
   flow, `record stop`. Short segments are easier to redo than one long take.
2. Caption each segment with ffmpeg `drawtext`, re-encoding every segment
   with the same codec, size and frame rate.
3. Join them with the concat demuxer (`ffmpeg -f concat -safe 0 -i list.txt -c copy out.mp4`).
4. Watch the result, or pull frames from each segment, before sending it.
   Check that every caption matches what is on screen.
