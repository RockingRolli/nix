{ pkgs, ... }:

# Obsidian note-taking app. Imported by desktop-work and laptop.
{
  # Obsidian is unfree. allowUnfreePackages merges additively across modules,
  # same as ./spotify.nix.
  nixpkgs.config.allowUnfreePackages = [ "obsidian" ];

  environment.systemPackages = [ pkgs.obsidian ];
}
