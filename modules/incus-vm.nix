{ config, lib, pkgs, modulesPath, ... }:

# Guest side of an Incus VM. nixpkgs' incus-virtual-machine profile fixes the
# disk layout (by-label root + ESP), bootloader and incus-agent, so Incus
# hosts need no hardware-configuration file. The upstream images:nixos/* VM
# images are built from the same profile: launch one, then switch it to the
# host config (raiser: `task vm:nixos-bootstrap HOST=<host>`). After that the
# VM updates like any other host (nh / nixos-rebuild).

{
  imports = [ (modulesPath + "/virtualisation/incus-virtual-machine.nix") ];

  # The profile allows passwordless root login on the console (meant for
  # throwaway images). Access is via the SSH keys from base.nix instead.
  users.users.root.initialHashedPassword = lib.mkForce "!";

  # Identify to DHCP by MAC instead of dhcpcd's DUID, which is generated on
  # first boot: a recreated VM keeps its MAC (pinned in raiser's tofu/) and
  # thereby its lease/reservation.
  networking.dhcpcd.extraConfig = "clientid";

  # The profile pulls in profiles/minimal.nix; man pages and fish completions
  # are worth having on a dev box.
  documentation.man.enable = true;
  programs.fish.generateCompletions = true;

  # A host that leaves networking.hostName empty takes the Incus instance name
  # instead, so one config can serve several VMs. incus-agent serves it on the
  # guest API (`local-hostname:` in /1.0/meta-data). The socket is root-only,
  # so a curl as rvo gets nothing. Ordered before dhcpcd so the lease request
  # already carries the name; written to the kernel directly, like incus-agent
  # itself does, because hostnamed needs D-Bus this early. If it fails, the VM
  # boots as "localhost" and the journal of this unit says why.
  systemd.services.incus-hostname = lib.mkIf (config.networking.hostName == "") {
    description = "Set hostname from the Incus instance name";
    wantedBy = [ "multi-user.target" ];
    after = [ "incus-agent.service" ];
    wants = [ "incus-agent.service" ];
    before = [ "dhcpcd.service" "network-pre.target" ];
    unitConfig.DefaultDependencies = false;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [ pkgs.curl pkgs.gnused ];
    script = ''
      name=$(curl -sSf --retry 10 --retry-connrefused --retry-all-errors --retry-delay 1 \
        --unix-socket /dev/incus/sock http://custom.socket/1.0/meta-data \
        | sed -n 's/^local-hostname: *//p')
      case "$name" in
        "" | *[!a-zA-Z0-9-]* | -*)
          echo "no usable local-hostname from the Incus guest API: '$name'" >&2
          exit 1 ;;
      esac
      printf '%s' "$name" > /proc/sys/kernel/hostname
      echo "hostname set to $name"
    '';
  };
}
