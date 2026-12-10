{ ... }:

# raiser dev VM on the Incus cluster (raiser's tofu/, project playground): a
# dev-vm plus the raiser tooling. Fully disposable: everything comes from this
# flake, checkouts get cloned again. Hostname and nh pinning work as in dev-vm.

{
  imports = [ ./dev-vm.nix ];

  home-manager.users.rvo.imports = [ ../home/raiser.nix ];
}
