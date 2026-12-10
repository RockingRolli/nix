{ pkgs, ... }:

# Tools for infrastructure work on every dev environment (dev-vm and raiser-dev,
# laptop, desktop-work): OpenTofu, the Incus client for the cluster (CLI only, no
# daemon), and prettier. raiser's Taskfile and Claude hooks call all three, so
# home/raiser.nix imports this too.
{
  home.packages = with pkgs; [
    opentofu
    incus.client
    prettier
  ];
}
