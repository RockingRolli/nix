# nix

Per-project NixOS dev VMs + portable home-manager (fish) config, shared from one
flake.

- One `nixosConfigurations.<vm>` per project VM. Mix-and-match by which modules
  the host file imports.
- `home/common.nix` is the constant: identical fish/git/dev-tool/Claude-Code
  setup across every machine, plus a standalone `homeConfigurations.rvo` so
  the same config works on non-NixOS hosts (e.g. Fedora).
- `nix-ld` is enabled at the system level so `uv`, `pnpm`, and `rustup` work
  without per-project `.nix` files. Project repos stay clean — reproducibility
  there comes from `uv.lock` / `pnpm-lock.yaml` / `Cargo.lock`.
- Project-level services (postgres, redis, etc.) run in containers inside the
  project repo, not as NixOS service modules. The host config only enables the
  container runtime; what runs on top is the project's concern.

## Layout

```
flake.nix                  # inputs + mkHost + outputs
modules/
  base.nix                 # nix-ld, user, ssh, firewall, flakes, nh, sudo rules
  incus-vm.nix             # Incus VM guest: disk/boot from the profile, hostname from Incus
  virtualisation/
    docker.nix             # container runtime used by every host
    podman.nix             # alternative runtime (mutually exclusive with docker.nix)
  desktop.nix              # GUI base: pipewire, polkit, networkmanager, fonts, dconf, xdg-portal
  desktop/
    niri.nix               # programs.niri.enable + programs.dux-shell.enable + tuigreet login
    vm.nix                 # spice-vdagentd + qemuGuest (guest-side conveniences)
  workstation.nix          # imports desktop + bare-metal bits: firmware, graphics, power, fwupd, bluetooth
  laptop.nix               # imports workstation + mobility extras
  services/
    code-server.nix        # OPTIONAL: services.code-server on 127.0.0.1
home/
  common.nix               # shared user config: fish + dev tools + Claude Code
  gui.nix                  # GUI HM additions on top of common: ghostty + GTK/Qt theming
  gaming.nix               # Lutris, on top of modules/gaming.nix
  infra-tools.nix          # OpenTofu, Incus client, prettier
hosts/
  dev-vm.nix               # headless Incus dev VM, shared by several VMs
  raiser-dev.nix           # dev-vm + raiser tooling
  desktop-work.nix         # base + workstation + desktop/niri + gaming (GMKtec NucBox K12)
  laptop.nix               # base + laptop + desktop/niri
  dev-desktop.nix          # base + desktop + desktop/niri + desktop/vm (GUI VM)
  hardware/                # bare-metal and non-Incus VM hosts only
    desktop-work.nix
    laptop.nix
    dev-desktop.nix        # placeholder until install regenerates
```

## Defining a host

Each `hosts/<name>.nix` is a thin imports list (hardware + base + whichever
modules that host needs) plus its hostname and bootloader. `mkHost` in
`flake.nix` wires it up with home-manager.

## Day-to-day workflow

```
nixos-rebuild switch --flake github:RockingRolli/nix#dev-vm
nixos-rebuild switch --flake github:RockingRolli/nix#desktop-work
```

(`sys-pull` does the same through `nh`; see CLAUDE.md.)

Local iteration (cloned repo):

```
sudo nixos-rebuild switch --flake .#<host>
```

The `dev-desktop` host adds a SPICE-accessed niri+DMS desktop on top of the
same base. Connect via virt-manager's built-in viewer (libvirt) or Proxmox's
SPICE button — tuigreet prompts on tty1, then niri-session launches with DMS.

**One-time post-install step on dev-desktop**: log in once, then run
`dms setup niri` (interactive TUI) to populate `~/.config/niri/` with the
DMS-aware niri config fragments. DMS owns this directory as user-mutable
state — Home Manager does not write it.

**Git gotcha:** flakes only see files that are tracked by git. After creating
or renaming any file, run `git add <path>` before rebuilding or Nix will act
as if the file does not exist.

## Adding/removing a feature

A host file is just an imports list. Add code-server to `dev-vm`:

```nix
imports = [
  ../modules/incus-vm.nix
  ../modules/base.nix
  ../modules/virtualisation/docker.nix
  ../modules/services/code-server.nix
];
```

To drop a feature, delete its import line.

## Reaching code-server

It binds to `127.0.0.1:4444` and is not exposed by the firewall. Forward over
SSH from your laptop:

```
ssh -L 4444:localhost:4444 rvo@<vm-host>
```

Then open <http://localhost:4444>.

## First-install bootstrap

`nixos-rebuild --flake` assumes the target is already NixOS. The first time you
provision a VM you need to get NixOS onto it.

### Incus

Incus VMs (`dev-vm`, `raiser-dev`) need no hardware file. They are defined in
raiser's `tofu/`, boot the upstream `images:nixos/*` image, and get switched to
their config with `task vm:nixos-bootstrap HOST=<config> VM=<instance>` there.

### Proxmox VE

1. Upload the NixOS minimal ISO to the Proxmox local ISO storage.
2. Create a VM: BIOS = SeaBIOS (so the placeholder GRUB layout works as-is),
   disk = SCSI on `virtio-scsi`, at least 8 GiB RAM and 4 vCPU for builds.
3. Boot the ISO, partition + format with label `nixos`:
   ```
   parted /dev/sda -- mklabel msdos
   parted /dev/sda -- mkpart primary 1MiB 100%
   mkfs.ext4 -L nixos /dev/sda1
   mount /dev/disk/by-label/nixos /mnt
   ```
4. Get the flake onto /mnt and generate hardware-config:
   ```
   nix-shell -p git
   git clone https://github.com/RockingRolli/nix /mnt/etc/nixos-flake
   nixos-generate-config --root /mnt --dir /tmp/cfg
   cp /tmp/cfg/hardware-configuration.nix \
      /mnt/etc/nixos-flake/hosts/hardware/<host>.nix
   ```
   Note: `boot.loader.grub.*` settings live in `hosts/<name>.nix`, not in
   `hosts/hardware/<name>.nix`. The hardware file gets overwritten by this
   copy step at install; bootloader config stays in the host file across
   regenerations.
5. Install:
   ```
   nixos-install --flake /mnt/etc/nixos-flake#<host>
   reboot
   ```
6. Commit the regenerated `hosts/hardware/<host>.nix` from your laptop and
   push so future rebuilds see it.

Alternatively, `nixos-anywhere` from your laptop is faster:

```
nix run github:nix-community/nixos-anywhere -- \
  --generate-hardware-config nixos-generate-config hosts/hardware/<host>.nix \
  --flake .#<host> root@<vm-ip>
```

(Boot the Proxmox VM into any Linux rescue/live env first so nixos-anywhere can
SSH in as root and take over.)

### libvirt/KVM

```
virt-install --name <host> --memory 8192 --vcpus 4 \
  --disk size=40,bus=virtio --network bridge=virbr0 \
  --cdrom /var/lib/libvirt/images/nixos-minimal.iso --osinfo nixos-unknown
```

Then partition/install as in the Proxmox steps. nixos-anywhere works the same
way once the VM has a reachable SSH.

## Fedora (standalone home-manager)

The same fish/dev-tool setup, applied to your Fedora machines:

```
nix run home-manager/release-26.05 -- switch --flake github:RockingRolli/nix#rvo
```

To make fish the login shell on Fedora:

```
which fish | sudo tee -a /etc/shells
chsh -s "$(which fish)"
```

(NixOS handles this automatically via `users.users.rvo.shell` in
`modules/base.nix`; on Fedora `chsh` is the standard way.)

## Validation

```
nix flake check
nix build .#nixosConfigurations.<host>.config.system.build.toplevel --dry-run
```
