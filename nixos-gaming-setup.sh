#!/usr/bin/env bash
# nixos-gaming-setup.sh -- set up the base gaming stack on NixOS.
#
# Asks a few questions (GPU, extras), then writes gaming.nix next to your
# configuration.nix and adds it to its imports: Steam, GE-Proton, GameMode,
# MangoHud, graphics drivers and the tools you pick. Your desktop or window
# manager stays exactly as it is (you chose it in the installer).
# configuration.nix is backed up first. Nothing is installed until the
# rebuild at the end, which asks before it runs.
#
# Run it:
#   sudo bash nixos-gaming-setup.sh
#
# Flake-based configs: gaming.nix is written the same way, but you add it to
# your flake's modules list yourself (the script tells you how).
#
# Made by crosseyedCOBRA (https://github.com/crosseyedCOBRA/nixos-gaming-setup).
# Read it before you run it -- that goes for any script.
set -euo pipefail

NIXOS_DIR="${NIXOS_DIR:-/etc/nixos}"
CONFIG="$NIXOS_DIR/configuration.nix"
STAMP="$(date +%Y%m%d-%H%M%S)"

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
info() { printf '  %s\n' "$*"; }
warn() { printf '\033[33m  ! %s\033[0m\n' "$*"; }
die()  { printf '\033[31mError: %s\033[0m\n' "$*" >&2; exit 1; }

ask_yn() { # ask_yn "question" default(y/n)
  local q=$1 def=$2 ans hint
  [[ $def == y ]] && hint="[Y/n]" || hint="[y/N]"
  read -r -p "  $q $hint " ans || true
  ans=${ans:-$def}
  [[ ${ans,,} == y* ]]
}

ask_choice() { # ask_choice "question" default option1 option2 ...
  local q=$1 def=$2; shift 2
  local i=1 opt ans
  printf '  %s\n' "$q" >&2
  for opt in "$@"; do printf '    %d) %s\n' "$i" "$opt" >&2; i=$((i + 1)); done
  while true; do
    read -r -p "  Choose 1-$# [$def]: " ans || true
    ans=${ans:-$def}
    if [[ $ans =~ ^[0-9]+$ ]] && (( ans >= 1 && ans <= $# )); then echo "$ans"; return; fi
    printf '  Please type a number from 1 to %d.\n' "$#" >&2
  done
}

# --- Checks -----------------------------------------------------------------
[[ -e /etc/NIXOS || -n ${NIXOS_DIR_TEST:-} ]] || die "this doesn't look like NixOS (/etc/NIXOS is missing)."
[[ -f $CONFIG ]] || die "$CONFIG not found."
[[ -w $NIXOS_DIR ]] || die "can't write to $NIXOS_DIR. Run it with sudo."
FLAKE=no
[[ -f $NIXOS_DIR/flake.nix ]] && FLAKE=yes

echo
bold "NixOS gaming setup"
info "This writes gaming.nix into $NIXOS_DIR. Your desktop or window manager stays as it is."
info "Your configuration.nix is backed up first."
echo

# --- GPU --------------------------------------------------------------------
# Read the PCI vendor IDs the kernel reports, so this works without lspci.
# A dedicated NVIDIA or AMD card wins over integrated Intel graphics.
detected=""
vendors=$(cat "${DRM_DIR:-/sys/class/drm}"/card*/device/vendor 2>/dev/null || true)
case $vendors in
  *0x10de*) detected=2; info "Detected an NVIDIA graphics card." ;;
  *0x1002*) detected=1; info "Detected an AMD graphics card." ;;
  *0x8086*) detected=3; info "Detected Intel graphics." ;;
  # Virtual machines (QEMU/virtio, SPICE, VirtualBox, VMware): the Intel option
  # uses the generic driver, which is the one that works there.
  *0x1af4*|*0x1234*|*0x1b36*|*0x80ee*|*0x15ad*)
    detected=3; info "This looks like a virtual machine. Option 3 uses the generic driver, which works here." ;;
esac
bold "1. Graphics card"
gpu=$(ask_choice "Which GPU are you gaming on?" "${detected:-1}" "AMD (Radeon)" "NVIDIA (GeForce)" "Intel (Arc or integrated)")
nvidia_open=true; nvidia_pkg=stable
if [[ $gpu == 2 ]]; then
  if ! ask_yn "Is it a GTX 16-series, RTX 20-series or newer? (GTX 900 and 10-series: answer no)" y; then
    # NVIDIA dropped these cards after the 580 driver.
    nvidia_open=false; nvidia_pkg=legacy_580
    info "Using NVIDIA's 580 driver, the last one that supports GTX 900 and 10-series cards."
  fi
fi
echo

# --- Extras -----------------------------------------------------------------
bold "2. Extras"
heroic=no; lutris=no; protonupqt=no; vesktop=no; obs=no; latestkernel=no
ask_yn "Heroic Games Launcher (Epic, GOG and Amazon games)?" y && heroic=yes
ask_yn "Lutris (everything else: other launchers, emulators)?" n && lutris=yes
ask_yn "ProtonUp-Qt (install other Proton builds by hand)?" y && protonupqt=yes
ask_yn "Discord (Vesktop, which handles screen sharing on Wayland better)?" n && vesktop=yes
ask_yn "OBS Studio (recording and streaming)?" n && obs=yes
if [[ $gpu == 2 ]]; then
  info "Newest kernel: off for NVIDIA by default (the driver can lag behind brand-new kernels)."
  ask_yn "Use the newest kernel anyway?" n && latestkernel=yes
else
  ask_yn "Use the newest stable kernel (better support for new hardware and ntsync)?" y && latestkernel=yes
fi
echo

# --- Write gaming.nix ---------------------------------------------------------
case $gpu in
  1) gpu_name="AMD";    drivers='"amdgpu"' ;;
  2) gpu_name="NVIDIA"; drivers='"nvidia"' ;;
  3) gpu_name="Intel";  drivers='"modesetting"' ;;
esac

tools=("mangohud # FPS, temperatures and frame-time overlay")
[[ $heroic == yes ]]     && tools+=("heroic # Epic, GOG and Amazon games")
[[ $lutris == yes ]]     && tools+=("lutris # other launchers and emulators")
[[ $protonupqt == yes ]] && tools+=("protonup-qt # install other Proton builds by hand")
[[ $vesktop == yes ]]    && tools+=("vesktop # Discord")

{
cat <<EOF
# gaming.nix -- written by nixos-gaming-setup.sh on $(date +%Y-%m-%d) for an $gpu_name GPU.
# Edit it like any other module, then: sudo nixos-rebuild switch
{ config, pkgs, ... }:

{
  # Steam and most games are unfree software.
  nixpkgs.config.allowUnfree = true;

  # --- Graphics -------------------------------------------------------------
  hardware.graphics = {
    enable = true;
    enable32Bit = true; # 32-bit libraries, needed by Steam and many games
EOF
if [[ $gpu == 3 ]]; then
cat <<'EOF'
    extraPackages = [ pkgs.intel-media-driver ]; # video decoding on newer Intel GPUs
EOF
fi
cat <<EOF
  };
  services.xserver.videoDrivers = [ $drivers ];
EOF
if [[ $gpu == 2 ]]; then
cat <<EOF
  hardware.nvidia = {
    modesetting.enable = true; # needed for Wayland
    open = $nvidia_open; # open kernel module: true for GTX 16-series, RTX 20-series and newer
    nvidiaSettings = true; # the nvidia-settings app
    package = config.boot.kernelPackages.nvidiaPackages.$nvidia_pkg; # GTX 900 and 10-series need legacy_580
  };
EOF
fi
cat <<'EOF'

  # --- Steam ----------------------------------------------------------------
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true; # Steam Remote Play
    localNetworkGameTransfers.openFirewall = true; # copy games between PCs on your LAN
    gamescopeSession.enable = true; # a "Steam Big Picture" session at the login screen
    extraCompatPackages = [ pkgs.proton-ge-bin ]; # GE-Proton, installed and updated by Nix
    extraPackages = [ pkgs.mangohud ]; # so MangoHud also works inside Steam's runtime
    protontricks.enable = true; # winetricks for Proton games
  };

  # --- GameMode -------------------------------------------------------------
  programs.gamemode.enable = true; # launch option: gamemoderun %command%

  # --- Tools ----------------------------------------------------------------
  environment.systemPackages = with pkgs; [
EOF
for t in "${tools[@]}"; do printf '    %s\n' "$t"; done
cat <<'EOF'
  ];
EOF
if [[ $obs == yes ]]; then
cat <<'EOF'

  # --- OBS Studio -------------------------------------------------------------
  programs.obs-studio = {
    enable = true;
    enableVirtualCamera = true; # OBS as a webcam in Discord and browsers
  };
EOF
fi
cat <<'EOF'

  # --- Fixes worth having ---------------------------------------------------
  # Memory-map limit, matching SteamOS. Some Unreal Engine 5 games crash under
  # Proton when it's too low.
  boot.kernel.sysctl."vm.max_map_count" = 2147483642;
EOF
if [[ $latestkernel == yes ]]; then
cat <<'EOF'

  # Newest stable kernel, plus ntsync, which newer Proton and Wine use for
  # faster Windows-style synchronization.
  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.kernelModules = [ "ntsync" ];
EOF
fi
echo "}"
} > "$NIXOS_DIR/gaming.nix.new"

# --- Install the files ----------------------------------------------------------
for f in gaming.nix; do
  [[ -f $NIXOS_DIR/$f.new ]] || continue
  if [[ -f $NIXOS_DIR/$f ]]; then
    cp "$NIXOS_DIR/$f" "$NIXOS_DIR/$f.bak-$STAMP"
    info "Backed up your old $f to $f.bak-$STAMP"
  fi
  mv "$NIXOS_DIR/$f.new" "$NIXOS_DIR/$f"
  info "Wrote $NIXOS_DIR/$f"
done

modules=("./gaming.nix")

# --- Add the imports ----------------------------------------------------------
if [[ $FLAKE == yes ]]; then
  echo
  bold "Your config uses a flake."
  info "Add this to the modules list in $NIXOS_DIR/flake.nix (or import it from configuration.nix):"
  for m in "${modules[@]}"; do info "  $m"; done
  info "If that folder is a git repo, run 'git add gaming.nix' first, or Nix won't see the file."
  info "Then rebuild with: sudo nixos-rebuild switch --flake $NIXOS_DIR#\$(hostname)"
  exit 0
fi

cp "$CONFIG" "$CONFIG.bak-$STAMP"
info "Backed up configuration.nix to configuration.nix.bak-$STAMP"
added=0
for m in "${modules[@]}"; do
  if grep -q "$m" "$CONFIG"; then
    info "$m is already imported."
    continue
  fi
  if grep -q './hardware-configuration.nix' "$CONFIG"; then
    # put it right after hardware-configuration.nix in the imports list
    sed -i "0,\#./hardware-configuration.nix#s##./hardware-configuration.nix\n      $m#" "$CONFIG"
    added=1
  else
    warn "Couldn't find the imports list. Add $m to imports in configuration.nix yourself."
  fi
done
[[ $added == 1 ]] && info "Added ./gaming.nix to the imports in configuration.nix."

# --- Rebuild -------------------------------------------------------------------
echo
bold "3. Rebuild"
info "Checking that the new configuration builds (nothing changes yet)..."
if [[ -n ${NIXOS_DIR_TEST:-} ]]; then
  info "(test mode: skipping nixos-rebuild)"
  exit 0
fi
log=$(mktemp)
if ! nixos-rebuild dry-build >"$log" 2>&1; then
  tail -n 40 "$log"
  warn "The configuration didn't build. Your old files are backed up with .bak-$STAMP;"
  warn "fix the error above, or copy the backups back to undo."
  exit 1
fi
info "It builds. What the rebuild will do:"
grep -E 'will be (built|fetched)' "$log" | sed 's/^/  /' || info "  nothing new to download"
rm -f "$log"
if ask_yn "Build it and switch to it now?" y; then
  if ! nixos-rebuild switch; then
    warn "The rebuild reported a problem; read the messages above."
    warn "If only a service failed to restart, a reboot usually sorts it out."
    exit 1
  fi
  echo
  bold "Done. Reboot now, so the new graphics driver and kernel are in use."
  info "After the reboot, open Steam, sign in, and GE-Proton is already in each game's Compatibility list."
  info "To undo: pick the previous generation in the boot menu, or restore the .bak-$STAMP files and rebuild."
else
  info "Not switched. When you're ready: sudo nixos-rebuild switch"
fi
