# Wayland desktop notes

- `compositors/niri/hosts/sietch.kdl` pins DP-1 (an AOC CU34G2XP ultrawide on the RTX 3090) to 180 Hz, the highest rate the panel offers. If the output comes up black or flickers after a monitor, cable or driver change, add `max-bpc 8` to the output first; only then pin a lower refresh rate from `niri msg outputs`.
- Give the Dells the same positions in `compositors/niri/hosts/jacurutu.kdl` and `compositors/niri/hosts/jacurutu-kanshi.conf`. Kanshi applies its positions over niri's whenever the laptop docks, and turning the laptop screen back on would overlap a Dell placed at 0,0.
- Keep every Dictator call in `swaylock.nix` bounded and non-fatal (`timeout 3`, `|| true`). The lock script releases Dictator's microphone before swaylock and resumes it on exit, and a hung or failing Dictator must never stop the screen from locking.
- The hidden nm-applet and blueman autostart entries in `quickshell/default.nix` exist because Stillsuit provides the network and Bluetooth controls, while the packages stay installed for `nm-connection-editor` and `blueman-manager`. Remove the overrides if Stillsuit stops providing those controls.
