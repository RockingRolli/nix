{ config, ... }:

# wss on PATH, linked from bin/ in the clone at ~/dev/nix, so edits take effect
# without a rebuild. Each host importing this needs that clone.
#
# wss switches DP-1 and DP-2 together between pairs of named workspaces, and
# `wss tepavi` also opens a ghostty attached to zellij on tepavi-dev and zed on
# psysolutions there. The outputs are desktop-work's, so only that host imports it.
let
  home = config.home.homeDirectory;
in
{
  home.sessionPath = [ "${home}/.local/bin" ];
  home.file.".local/bin/wss".source =
    config.lib.file.mkOutOfStoreSymlink "${home}/dev/nix/bin/wss";
}
