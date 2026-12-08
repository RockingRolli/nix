{ pkgs, ... }:

# OpenDeck, Stream Deck software that runs Elgato SDK plugins. Packaged from
# the upstream .deb in ../pkgs/opendeck.nix. Imported by desktop-work.
#
# Plugins downloaded at runtime: native Linux ones run through nix-ld
# (base.nix). Node.js plugins need nodejs, Windows-only ones need Wine; neither
# is installed until a plugin actually needs it.
#
# On niri, per-app profile switching only sees XWayland windows: upstream finds
# the active window through an X11-only library.
let
  opendeck = pkgs.callPackage ../pkgs/opendeck.nix { };
in
{
  environment.systemPackages = [ opendeck ];

  # The upstream rules (uaccess tag), without which the device does not show
  # up. Replug the Stream Deck or reboot after the first switch.
  services.udev.packages = [ opendeck ];
}
