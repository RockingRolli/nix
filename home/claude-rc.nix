{ config, pkgs, lib, ... }:

# `claude remote-control` as the user service claude-rc, so the VM's Claude
# workspace is reachable from claude.ai/code and the app without an open
# terminal. Dev VMs share one config and get their hostname at boot, so the
# folder and name are looked up by hostname at start; a VM missing from the
# table leaves the service inactive. The folder must already be trusted: run
# `claude` there once.
#
#   journalctl --user -u claude-rc     # output, including the session URL
#   systemctl --user restart claude-rc # ends every session it runs
let
  home = config.home.homeDirectory;

  # hostname -> folder below ~ and the name shown in claude.ai/code
  workspaces = {
    tepavi-dev = { dir = "dev/psysolutions"; name = "tepavi-workspace"; };
    raiser-dev = { dir = "dev/raiser"; name = "raiser-workspace"; };
  };

  start = pkgs.writeShellScript "claude-rc" ''
    # The user manager of a lingering user can start before incus-vm.nix has
    # set the hostname, which would then still be the default.
    for _ in $(seq 120); do
      [ "$(systemctl is-active incus-hostname.service)" = active ] && break
      sleep 1
    done
    host=$(< /proc/sys/kernel/hostname)
    case $host in
      ${lib.concatStrings (lib.mapAttrsToList (host: w: ''
        ${host}) dir=${lib.escapeShellArg "${home}/${w.dir}"} name=${lib.escapeShellArg w.name} ;;
      '') workspaces)}
      *)
        echo "no workspace for $host in home/claude-rc.nix, not starting"
        exit 0 ;;
    esac

    # The environment of a login shell, which the user manager lacks, so the
    # sessions find the same tools: home-manager's variables and sessionPath
    # (pnpm), and the mise shims, which only the interactive shell sets up.
    . ${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh
    export PATH="${home}/.local/share/mise/shims:$PATH"

    cd "$dir"
    exec claude remote-control --name "$name" --spawn same-dir
  '';
in
{
  systemd.user.services.claude-rc = {
    Unit = {
      Description = "Claude Code remote control";
      # A switch must not end running sessions; a new Claude version or
      # config takes over at the next restart or reboot.
      X-RestartIfChanged = false;
    };
    Service = {
      ExecStart = "${start}";
      # The forwarded agent, through the link ssh-agent-forward.nix keeps
      # current; no keys while nobody is connected.
      Environment = [ "SSH_AUTH_SOCK=${home}/.ssh/agent.sock" ];
      Restart = "on-failure";
      RestartSec = 10;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
