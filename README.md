# nixos-gaming-setup

One script to set up gaming on NixOS: Steam with GE-Proton, GameMode,
MangoHud, the right graphics drivers for your GPU, and a few optional extras.
It leaves your desktop or window manager alone.

You end up with one file, `/etc/nixos/gaming.nix`, that you can read, keep
and edit like any other NixOS module.

## Quick start

Run this after a normal NixOS install, with whatever desktop you picked.

```sh
curl -LO https://raw.githubusercontent.com/crosseyedCOBRA/nixos-gaming-setup/main/nixos-gaming-setup.sh
less nixos-gaming-setup.sh        # read it first: never run a script blind
sudo bash nixos-gaming-setup.sh
```

## What it asks

1. **Your GPU:** AMD, NVIDIA or Intel. It detects yours and suggests it.
   NVIDIA cards also get asked whether they're GTX 16-series, RTX 20-series or
   newer (current driver, open kernel module) or GTX 900 and 10-series (the 580
   driver, the last one that supports them). Anything older isn't covered.
2. **Extras:** Heroic (Epic, GOG, Amazon), Lutris, ProtonUp-Qt, Discord
   (Vesktop), OBS Studio, and the newest kernel (off by default on NVIDIA,
   since the driver can lag behind brand-new kernels).

## What it sets up

- **Steam**, with GE-Proton (installed and updated by Nix), Remote Play,
  local network game transfers, a Gamescope "Big Picture" login session and
  Protontricks
- **GameMode** (`gamemoderun %command%` in a game's launch options)
- **MangoHud** (`mangohud %command%`), also inside Steam's runtime
- **Graphics drivers** and 32-bit libraries for your GPU
- A higher **memory-map limit** (`vm.max_map_count`, matching SteamOS), which
  some Unreal Engine 5 games need under Proton
- With the newest kernel: **ntsync**, which newer Proton and Wine use
- Whichever extras you picked

## What it changes

- Writes `/etc/nixos/gaming.nix`.
- Backs up `/etc/nixos/configuration.nix` (as `configuration.nix.bak-<date>`)
  and adds `./gaming.nix` to its imports.
- Runs `nixos-rebuild dry-build` to check it builds, then asks before
  `nixos-rebuild switch`.

Nothing is installed until you say yes to the switch. Reboot afterwards, so the
new graphics driver and kernel are in use.

## Undo

- Pick the previous generation in the boot menu, or
- copy `configuration.nix.bak-<date>` back over `configuration.nix`, delete
  `gaming.nix`, and run `sudo nixos-rebuild switch`.

## Flakes

If `/etc/nixos/flake.nix` exists, the script still writes `gaming.nix`, but
you add it to your flake's modules list (or import it from
`configuration.nix`) yourself. It tells you what to add. If the folder is a git
repo, `git add gaming.nix` first, or Nix won't see the file. Then:

```sh
sudo nixos-rebuild switch --flake /etc/nixos#$(hostname)
```

## Tested

The script was run with the real `nixos-rebuild dry-build` on NixOS 26.11 for
AMD, NVIDIA (GTX 16 / RTX, and GTX 900 / 10-series) and Intel, and on 26.05 and
unstable. On a fresh Plasma install of 26.11, every extra turned on adds about
1.6 GB of downloads. It's a starting point, not a distro: read `gaming.nix`
afterwards and make it yours.

---

Made by [crosseyedCOBRA](https://www.youtube.com/@crosseyedCOBRA) for the
NixOS gaming series on YouTube.
