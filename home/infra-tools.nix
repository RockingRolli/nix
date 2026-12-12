{ pkgs, ... }:

# Tools for infrastructure work on every dev environment (dev-vm and raiser-dev,
# laptop, desktop-work): OpenTofu, the Incus client for the cluster (CLI only, no
# daemon), and prettier. raiser's Taskfile and Claude hooks call all three, so
# home/raiser.nix imports this too. Also the PostgreSQL client tools (psql,
# pg_dump) for the databases projects run in containers; the package carries the
# server binaries too, but no service is enabled.
{
  home.packages = with pkgs; [
    opentofu
    incus.client
    prettier
    postgresql
  ];
}
