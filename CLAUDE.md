# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A single Nix flake that produces two kinds of outputs from one shared base:

- `nixosConfigurations.<name>` — per-project NixOS dev VMs (headless or GUI).
- `homeConfigurations.rvo` — a standalone home-manager config so the same
  fish/dev-tool/Claude-Code setup runs on non-NixOS hosts (e.g. Fedora).

The design intent: project repos stay free of `.nix` files. `nix-ld` is enabled
system-wide so `uv`, `pnpm`, and `rustup` toolchains run unmodified;
reproducibility for projects comes from their own lockfiles. Project services
(postgres, redis) run in containers inside the project repo, never as NixOS modules
— the host config only enables the container runtime.

## Commands

Validate before considering any change done:

```
nix flake check
nix build .#nixosConfigurations.<host>.config.system.build.toplevel --dry-run
```

Apply changes. `nh` is enabled in `modules/base.nix` with `NH_FLAKE` set to the
github ref; the `sys-*` entries are fish abbreviations in `home/common.nix`
`shellAbbrs` that expand to the real `nh` command:

```
sys-pull       # → nh os switch --refresh   (build + activate + make boot default)
sys-test       # → nh os test --refresh     (in-memory, reverts on reboot)
sys-rollback   # → nh os rollback
sys-gc         # → nh clean all --keep-since 7d --optimise
sys-local      # → nh os switch ~/dev/nix        (dev machines only)
sys-update     # → nix flake update --flake ~/dev/nix   (dev machines only)
```

`sys-local` builds the working tree rather than github, for in-progress work.
The host is taken from `hostname`, so it needs no per-machine variant; pass
`-H <host>` to override. Flakes only see tracked files — `git add` before it.

`nh os switch` prints the closure diff itself, so there is no diff verb.
`nh os info` lists generations. Switching prompts for a sudo password — see the
comment above `security.sudo.extraRules` in `modules/base.nix`.

`sys-update` needs a clone. Github is the source of truth, so inputs get bumped
and pushed from a dev machine. Do not pass `--update` to `nh os switch` on a
pull-only host: against a github ref it evaluates fresh inputs but cannot
persist the lock, silently desyncing that machine.

Local iteration in a cloned repo (instead of the github flake nh uses):

```
sudo nixos-rebuild switch --flake .#<host>
```

Standalone home-manager (Fedora etc.):

```
nix run home-manager/release-26.05 -- switch --flake github:RockingRolli/nix#rvo
```

**Git gotcha (load-bearing):** flakes only see git-tracked files. After creating
or renaming any `.nix` file you MUST `git add <path>` before any rebuild/check,
or Nix evaluates as if the file doesn't exist.

## Architecture

A host is assembled by composing modules. There is no monolithic config — each
`hosts/<name>.nix` is a thin imports list plus host-specific bits (hostname,
bootloader, which home-manager profiles to layer).

**Host builder in `flake.nix`:** `nixosConfigurations` maps each name to
`./hosts/<name>.nix` through `mkHost`, which also passes the name on to modules
as `hostConfigName`. Each host file is a thin imports list (hardware + base +
whichever modules that host needs) plus hostname and bootloader.

**Layering model:**

- `modules/base.nix` — the floor every host stands on: nix-ld, the `rvo` user,
  sshd, firewall, flakes, `programs.nh` (with `NH_FLAKE`), sudo rules. It is
  container-runtime-agnostic.
- `modules/virtualisation/{podman,docker}.nix` — the container runtime. Every
  host imports **exactly one** (they're mutually exclusive — both own the
  `docker` CLI and daemon socket, so importing both is a build-time conflict).
  Every host currently uses `docker.nix` (Docker + compose v2). `podman.nix`
  (with `dockerCompat`) is kept as the alternative, imported by no host. The
  `d`/`dc` fish functions in
  `home/common.nix` detect the runtime at shell startup, so the one shared home
  config works on both.
- `modules/desktop.nix` + `modules/desktop/niri.nix` — GUI layer, used by
  `dev-desktop`, `desktop-work`, and `laptop`. Compositor config is system-side
  here; user-side theming is separate. `dev-desktop` adds `desktop/vm.nix`
  (guest conveniences).
- `modules/workstation.nix` — `desktop.nix` plus what bare metal needs whatever
  its form factor (firmware, graphics, power, fwupd, bluetooth). `desktop-work` imports
  it directly; `modules/laptop.nix` imports it and adds battery, touchpad,
  fingerprint and other ThinkPad bits.
- `home/common.nix` — the user-config constant imported by every host AND by the
  standalone `homeConfigurations.rvo`. fish + dev tools + git + Claude Code.
- `home/zellij.nix` — Zellij, imported by `common.nix`, so on every host. The
  zjstatus plugin replaces the tab bar and starts with the hostname on a per-host
  color: a table in `hostBadge` for known hosts, a hash of the name for others.
  The layout overrides zellij's default, which drops its built-in swap layouts,
  so a copy lives in `home/zellij/swap-{tiled,floating}.kdl`. zjstatus asks for its
  permissions once per host: focus the bar and press `y`.
  A second layout, `tepavi`, adds a status column on the right
  (`home/zellij/sidebar.py`): tepavi's compose containers and the `claude-rc` user
  unit. It is not the default; `wss tepavi` starts its session with it. It has no
  tiled swap layouts, as zellij 0.46 cannot apply them with `children` inside a
  split, and opening a pane while the sidebar has focus splits the sidebar.
- `home/gui.nix` — GUI-only home-manager additions, layered on top of
  `common.nix` only for GUI hosts.
- `modules/gaming.nix` + `home/gaming.nix` — Steam, gamescope and gamemode on
  the system side, Lutris on the user side. Only `desktop-work` imports them.
- `modules/spotify.nix` — the Spotify client, allowed through
  `nixpkgs.config.allowUnfreePackages` (additive across modules, unlike the
  predicate in `gaming.nix`). Imported by `desktop-work` and `laptop`.
- `modules/obsidian.nix` — Obsidian, unfree-allowed the same way as Spotify.
  Imported by `desktop-work` and `laptop`.
- `modules/libreoffice.nix` — LibreOffice plus hunspell dictionaries (en_US,
  de_DE) for spell checking. Imported by `desktop-work` and `laptop`.
- `modules/opendeck.nix` — OpenDeck for the Stream Deck, repackaged from the
  upstream `.deb` in `pkgs/opendeck.nix`, plus its udev rules via
  `services.udev.packages`. Only `desktop-work` imports it.
- `home/raiser.nix` — `raiser` on PATH, linked from the venv in its clone at
  `~/dev/raiser`, plus its libvirt bindings from nixpkgs via `PYTHONPATH`.
  Imported by `desktop-work`, `laptop` and `raiser-dev`, and each needs that clone.
- `home/infra-tools.nix` — OpenTofu, the Incus client, prettier and the PostgreSQL
  client, for every dev environment: `dev-vm` (so `raiser-dev` too),
  `desktop-work` and `laptop`.
  `raiser.nix` imports it as well, because raiser's Taskfile calls these tools.
- `home/claude-rc.nix` — `claude remote-control` as the user service `claude-rc`,
  imported by `dev-vm` (so `raiser-dev` too), which also turns on linger. Folder and
  session name come from a table keyed by hostname, read at start; a VM missing from
  it leaves the service inactive. A switch does not restart it, so sessions survive.
- `home/workspaces.nix` — links `~/.local/bin/wss` to `bin/wss` in the clone at
  `~/dev/nix`, so edits apply without a rebuild; the host needs that clone.
  `wss <set>` switches DP-1 and DP-2 together between pairs of named workspaces
  (`<set>` and `<set>-2`, same position on both), and `wss tepavi` opens ghostty (zellij on `tepavi-dev`) and zed there. Only
  `desktop-work` imports it, as the output names are its own.
- `pkgs/` — package expressions for software not in nixpkgs, pulled in with
  `pkgs.callPackage ../pkgs/<name>.nix { }` from whichever module needs it.
  Not a module layer and not wired into the flake outputs (currently only
  OpenDeck, repackaged from its upstream `.deb`).

**Two separate layers — don't confuse them:** system modules (`modules/`) vs.
user/home-manager config (`home/`). Headless hosts import only `common.nix`; GUI
hosts add `gui.nix`. `home/common.nix` is wired into NixOS hosts via
`home-manager.users.rvo.imports` in each host file (NOT centrally), so a GUI host
can layer `gui.nix` without affecting headless hosts.

**Adding/removing a feature** = editing a host's imports list. To add code-server
to `desktop-work`, add `../modules/services/code-server.nix` to its imports. To drop
a service, delete its import line.

## Conventions specific to this repo

- Bootloader config (`boot.loader.grub.*`) lives in `hosts/<name>.nix`, NOT in
  `hosts/hardware/<name>.nix`. The hardware file is overwritten by
  `nixos-generate-config` at install time; keeping bootloader settings in the host
  file means they survive hardware-config regeneration.
- `users.mutableUsers = true` — passwords are deliberately NOT declared in this
  repo. They live in `/etc/shadow` and don't follow a rebuild to fresh disk. SSH
  keys, groups, shell, home dir are still declarative.
- System management is `sys-*` fish **abbreviations** (`common.nix`
  `shellAbbrs`), not functions — so the real `nh` command lands on the prompt,
  editable and covered by nh's own completions. Cost: abbreviations are
  interactive-only, so `ssh <host> sys-pull` does not work. If that is ever
  needed, use `programs.fish.functions` with `--wraps "nh os switch"`.
- tide prompt is configured via a content-hash sentinel in `common.nix`
  `interactiveShellInit`: editing `tideArgs` invalidates the hash and triggers
  exactly one re-configure on next shell. Don't hand-run `tide configure`.

## Incus dev VMs

`dev-vm` is a headless dev box on the Incus cluster. It imports `modules/incus-vm.nix`
instead of a hardware file. It is a config shared by several VMs, not one machine
(`tepavi-dev` runs it). `raiser-dev` is `dev-vm` plus `home/raiser.nix`, so changes for
every dev VM go in `hosts/dev-vm.nix`. The VMs themselves are defined in raiser's
`tofu/` and switched onto their config with `task vm:nixos-bootstrap` there.

The hostname is not tied to the config name:

- `networking.hostName = ""`, so `incus-vm.nix` sets the hostname at boot from the
  Incus instance name, read from the guest API (`/dev/incus/sock`, root-only).
- With no fixed hostname, `base.nix` pins `programs.nh.flake` to `#<config name>`
  (`hostConfigName` from `mkHost`), so `sys-pull` does not look the config up by
  hostname. `sys-local` still does, so where the two differ it needs `-H <config>`.

Moving an existing VM onto `dev-vm` takes one `nh os switch --refresh -H dev-vm`.
After that, `sys-pull` works.

## dev-desktop one-time step

After first login on `dev-desktop`, run `dms setup niri` (interactive TUI) once to
populate `~/.config/niri/`. DMS owns that directory as user-mutable state; Home
Manager does not write it.

## Dux Files one-time step

Add the floating rule for its open/save dialogs to `~/.config/niri/config.kdl`,
above the DMS includes. It can't be declared here because DMS owns that directory,
and `dms/windowrules.kdl` gets rewritten by DMS. Hosts using the dotfiles sync below
get it from there, so this only applies to `dev-desktop`:

```
window-rule {
    match app-id=r#"^dev\.duxlabs\.files$"# title=r#"^(Open|Save|Select|Upload|Export|Import)"#
    open-floating true
}
```

## Dotfiles sync

DMS and niri config is user-mutable, so it can't be declared here. On hosts that
import `home/dotfiles.nix`, `~/.config/dms` and `~/.config/niri` are symlinks into
`~/dotfiles`, which Syncthing (`modules/services/syncthing.nix`) syncs through a
server. Whole folders are linked because DMS adds files often; new files sync by
default and only the exceptions are listed.

Devices and folders are paired by hand in the web UI, so no device IDs land in this
public repo. `overrideDevices` and `overrideFolders` must stay off, or Syncthing
deletes that pairing. `.stignore` is not synced either, so each machine needs its
own copy of `~/dotfiles/.stignore` before its first sync:

```
// Per machine: the applied monitor layout
/niri/dms/outputs.kdl
// Generated from the theme
/niri/dms/colors.kdl
// Cloned plugin code, 4 MB including Git data
/dms/plugins
// Rollback copies DMS keeps piling up
/niri/config.kdl.backup*
/niri/config.kdl.dmsbackup*
// Leftovers from interrupted saves
*.tmp
// Vim swap files, which hold the contents of whatever is being edited
.*.swp
```

Adding a machine, in this order:

1. Enable Syncthing, add the `.stignore`, pair, and wait for the files to arrive.
   Do not import `home/dotfiles.nix` yet.
2. Back up its `~/.config/dms` and `~/.config/niri`.
3. Copy its own `niri/dms/outputs.kdl`, `niri/dms/colors.kdl` and `dms/plugins` into
   `~/dotfiles`. They are ignored, so they never arrive by sync, and `config.kdl`
   includes the first two.
4. Stop DMS, remove the two real folders, add the import and rebuild. Its other
   settings are replaced by what was synced.

Activation stops if `dms/settings.json` or `niri/dms/outputs.kdl` is missing from
`~/dotfiles`: dangling links could make DMS write defaults that sync over the good
settings. To undo the sync on a machine, drop the import, rebuild, and move the two
folders back to `~/.config`.

## SSH

`programs.ssh` in `home/common.nix` holds general behaviour only. Actual hosts live
in `~/dotfiles/ssh/`, to keep them out of this public repo. The generated config
includes `hosts`, an index that includes one file per group. A mistake in any of them
breaks `ssh` on every machine that has it, straight away and with no rebuild, so
check with `ssh -G <host>` after editing.

- Order matters: `IdentityFile` entries add up in the order read, so `generic` has
  to stay last in the index, or its `Host *` keys get offered before a host's own.
- `IdentitiesOnly` is set in `generic`, not here, because it also limits forwarded
  agents. Hosts without that file, like the VMs, have no key files and rely on every
  forwarded key being offered.
- With it on, a host with no rule only gets the fallback keys under `Host *`. Add a
  rule for anything needing another key.
- `home/gui.nix` runs a second agent, `ssh-agent-tepavi`, so a compromised server
  reached with agent forwarding can only use the keys in that agent. Hosts select
  it with `IdentityAgent` and `ForwardAgent`. Its keys get added on first use.
- Those two options need `${XDG_RUNTIME_DIR}/name.sock`. Without the braces, a value
  starting with `$` is read as a bare variable name, which is a config error.

## Design docs

`docs/superpowers/{specs,plans}/` holds dated design/spec markdown for larger
changes (e.g. the niri+DMS VM work). Consult these for the reasoning behind the
desktop setup.
