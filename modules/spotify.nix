{ pkgs, ... }:

# Spotify desktop client. Imported by desktop-work and laptop.
{
  # Spotify is unfree. allowUnfreePackages merges additively across modules,
  # unlike allowUnfreePredicate (a function, so a second definition would
  # clobber the one in ./gaming.nix), and composes with that predicate.
  nixpkgs.config.allowUnfreePackages = [ "spotify" ];

  environment.systemPackages = [ pkgs.spotify ];

  # Firewall left closed: base.nix opens only 22. Spotify Connect discovery
  # of other devices on the LAN would need UDP 5353 and TCP 57621.
}
