{ ... }:

# Generic headless dev VM on the Incus cluster, shared by every VM that runs it
# (currently `tepavi-dev`), and the base of raiser-dev. Nothing in here is
# specific to one VM: the hostname is the Incus instance name (see
# modules/incus-vm.nix), and because it is empty here, base.nix pins nh to the
# config's own name instead of looking it up by hostname.
#
# First switch of an existing VM onto this config (once; sys-pull after that):
#   nh os switch --refresh -H dev-vm
# A fresh VM: `task vm:nixos-bootstrap HOST=dev-vm VM=<name> PROJECT=<project>`
# in raiser.

{
  imports = [
    ../modules/incus-vm.nix
    ../modules/base.nix
    ../modules/virtualisation/docker.nix   # docker + compose v2 (not podman)
  ];

  # Empty: NixOS writes no /etc/hostname, and incus-vm.nix sets the hostname
  # from the instance name at boot.
  networking.hostName = "";

  home-manager.users.rvo.imports = [
    ../home/common.nix
    ../home/ssh-agent-forward.nix
    ../home/infra-tools.nix
    ../home/claude-rc.nix   # remote control, per VM by hostname
  ];

  # User services (claude-rc) start at boot, not with the first login.
  users.users.rvo.linger = true;

  system.stateVersion = "26.05";
}
