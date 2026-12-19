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
#
# Autostart is declared here, and OpenDeck's own "start on login" setting has
# to stay off. That setting writes ~/.config/autostart/opendeck.desktop with the
# path of the running binary, which under Nix is the store path of the inner
# .opendeck-wrapped: it skips the wrapper and its LD_LIBRARY_PATH, so the tray
# setup panics on login and leaves a dead instance holding the single-instance
# lock, and later launches silently hand off to it. The entry below runs the
# wrapper from PATH instead.
let
  opendeck = pkgs.callPackage ../pkgs/opendeck.nix { };
in
{
  environment.systemPackages = [ opendeck ];

  # The upstream rules (uaccess tag), without which the device does not show
  # up. Replug the Stream Deck or reboot after the first switch.
  services.udev.packages = [ opendeck ];

  home-manager.users.rvo.xdg.autostart = {
    enable = true;
    entries = [
      "${pkgs.makeDesktopItem {
        name = "opendeck";
        desktopName = "OpenDeck";
        exec = "opendeck --hide";
        noDisplay = true;
      }}/share/applications/opendeck.desktop"
    ];
  };
}
