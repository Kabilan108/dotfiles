# Wayland modules notes

## niri.nix

- Take niri from nixpkgs with no override. The build then comes from cache.nixos.org; any override makes both hosts compile it, and it is no longer in `ci/cache-packages`. If an unreleased fix is needed, override the source, add niri back to that list, and drop both at the next release.
- Keep the `polkit-kde-agent` user service. The nixpkgs niri module starts no polkit agent, so desktop apps that ask for a password would fail without a prompt.
- Keep `useNautilus = false`. Scout is the file chooser (`modules/home/scout.nix`), and the option would install Nautilus only to back the portal it replaces.
