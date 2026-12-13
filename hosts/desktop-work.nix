{ config, pkgs, lib, ... }:

# GMKtec NucBox K12 — bare-metal desktop running the same niri setup as laptop.
{
  imports = [
    ./hardware/desktop-work.nix
    ../modules/base.nix
    ../modules/virtualisation/docker.nix   # docker + compose v2 (not podman)
    ../modules/workstation.nix     # desktop.nix + firmware/graphics/bluetooth
    ../modules/performance.nix     # zram + build scheduling
    ../modules/desktop/niri.nix
    ../modules/gaming.nix          # steam + proton-ge + gamescope/gamemode
    ../modules/services/syncthing.nix
    ../modules/spotify.nix
    ../modules/obsidian.nix
    ../modules/libreoffice.nix
    ../modules/services/tailscale.nix
    ../modules/opendeck.nix        # Stream Deck
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.kernelPackages = pkgs.linuxPackages_latest;

  boot.supportedFilesystems = [ "nfs" ];

  # No swap on this host. performance.nix turns zram on for every host that
  # imports it, so it is forced off here; the disk has no swap either
  # (swapDevices = [ ] in the hardware file).
  zramSwap.enable = lib.mkForce false;

  networking.hostName = "desktop-work";

  time.timeZone = "Europe/Berlin";

  # GUI host: layer gui.nix on top of common.nix, plus Lutris.
  home-manager.users.rvo.imports = [
    ../home/common.nix
    ../home/gui.nix
    ../home/gaming.nix
    ../home/dotfiles.nix
    ../home/raiser.nix
    ../home/infra-tools.nix
    ../home/workspaces.nix   # `wss`: DP-1/DP-2 workspace pairs, tepavi layout
  ];

  # moonlight streams from a Sunshine host.
  home-manager.users.rvo.home.packages = with pkgs; [
    feather
    moonlight-qt
  ];

  system.stateVersion = "26.05";
}
