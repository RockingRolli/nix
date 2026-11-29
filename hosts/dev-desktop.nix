{ config, pkgs, lib, ... }:

{
  imports = [
    ./hardware/dev-desktop.nix
    ../modules/base.nix
    ../modules/virtualisation/docker.nix   # docker + compose v2 (not podman)
    ../modules/desktop.nix
    ../modules/desktop/niri.nix
    ../modules/desktop/vm.nix
  ];

  boot.loader.grub.enable = true;
  boot.loader.grub.device = "/dev/vda";
  boot.loader.grub.useOSProber = true;

  networking.hostName = "dev-desktop";

  # GUI host: layer gui.nix on top of common.nix. (Compositor config itself
  # lives on the system side in modules/desktop/niri.nix + programs.dux-shell;
  # gui.nix is just the user-side terminal/theming setup.)
  home-manager.users.rvo.imports = [
    ../home/common.nix
    ../home/gui.nix
  ];

  home-manager.users.rvo.home.packages = with pkgs; [
    zed-editor
  ];

  system.stateVersion = "26.05";
}
