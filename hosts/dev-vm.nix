{ config, pkgs, lib, ... }:

# Generic headless dev VM on the Incus cluster, shared by every VM that runs it
# (currently `tepavi-dev`). Nothing in here is specific to one VM: the hostname
# is the Incus instance name (see modules/incus-vm.nix), and nh is pinned to
# this config instead of looking it up by hostname.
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

  # base.nix points nh at the bare flake, which picks the config by hostname.
  # Several VMs with different names share this one, so name it explicitly.
  programs.nh.flake = lib.mkForce "github:RockingRolli/nix#dev-vm";

  home-manager.users.rvo.imports = [
    ../home/common.nix
    ../home/ssh-agent-forward.nix
  ];

  system.stateVersion = "26.05";
}
