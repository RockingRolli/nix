{ config, pkgs, ... }:

# For hosts reached with a forwarded agent (ForwardAgent in home/common.nix).
# Each SSH login gets its own agent socket, so a zellij session started in an
# earlier login points at a dead one after reconnecting. sshd runs ~/.ssh/rc
# on every login, before the shell: it repoints a stable symlink at the current
# socket, and SSH_AUTH_SOCK names the symlink. Processes that outlive the login
# (zellij, a Claude session) pick up the keys again with the next login; while
# nobody is connected the link dangles and there are no keys.
let
  sock = "${config.home.homeDirectory}/.ssh/agent.sock";
in
{
  home.file.".ssh/rc".text = ''
    if [ -S "$SSH_AUTH_SOCK" ] && [ "$SSH_AUTH_SOCK" != "${sock}" ]; then
      ${pkgs.coreutils}/bin/ln -sfn "$SSH_AUTH_SOCK" "${sock}"
    fi
  '';

  home.sessionVariables.SSH_AUTH_SOCK = sock;
}
