{ pkgs, ... }:

# `ws <set>` switches DP-1 and DP-2 together between pairs of named workspaces,
# and `ws tepavi` also opens a ghostty attached to zellij on tepavi-dev and zed on
# psysolutions there. The outputs are desktop-work's, so only that host imports it.
#
# niri, ghostty and zeditor come from PATH: `niri msg` has to match the running
# compositor, and niri starts the apps from its own environment anyway.
{
  home.packages = [
    (pkgs.writers.writePython3Bin "ws" {
      flakeIgnore = [ "E501" ];  # long lines; the script is formatted for 100 columns
    } (builtins.readFile ./workspaces.py))
  ];
}
