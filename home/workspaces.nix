{ config, ... }:

# Puts the repo's bin/ on PATH, from the clone at ~/dev/nix, so its scripts run
# straight from the working tree and edits take effect without a rebuild. Each
# host importing this needs that clone.
#
# bin/wss switches DP-1 and DP-2 together between pairs of named workspaces, and
# `wss tepavi` also opens a ghostty attached to zellij on tepavi-dev and zed on
# psysolutions there. The outputs are desktop-work's, so only that host imports it.
{
  home.sessionPath = [ "${config.home.homeDirectory}/dev/nix/bin" ];
}
