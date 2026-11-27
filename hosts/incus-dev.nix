{ config, pkgs, lib, ... }:

# Dev VM on the Incus cluster (raiser's tofu/, project playground). Fully
# disposable: everything comes from this flake, checkouts get cloned again.

{
  imports = [
    ../modules/incus-vm.nix
    ../modules/base.nix
    ../modules/virtualisation/podman.nix
  ];

  networking.hostName = "incus-dev";

  home-manager.users.rvo.imports = [
    ../home/common.nix
    ../home/raiser.nix
    ../home/ssh-agent-forward.nix
  ];

  system.stateVersion = "26.05";
}
