{
  config,
  pkgs,
  lib,
  hostConfigName,
  ...
}:

{
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  nix.settings.auto-optimise-store = true;
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  # `flake` sets NH_FLAKE, so `nh os switch` takes no arguments — the hostname
  # is auto-detected. Keep it a github ref: pull-only hosts must never build
  # from a local checkout. clean.enable stays off; nix.gc above already runs a
  # weekly timer and enabling both warns.
  #
  # A host without a fixed hostname (dev-vm, raiser-dev: incus-vm.nix sets it
  # from the instance name) has nothing to look up by, so nh gets the config's
  # own name from mkHost in flake.nix instead.
  programs.nh = {
    enable = true;
    flake = "github:RockingRolli/nix"
      + lib.optionalString (config.networking.hostName == "") "#${hostConfigName}";
  };

  # nix-ld: lets foreign dynamically-linked binaries (uv-installed Python
  # interpreters, pnpm/npm postinstall blobs, rustup toolchains, vendored
  # debuggers/LSPs) run on NixOS without per-project shell.nix or flakes.
  # This is the load-bearing piece that keeps project repos free of *.nix.
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    stdenv.cc.cc.lib
    zlib
    openssl
    libffi
    bzip2
    xz
    ncurses
    readline
    sqlite
    libxml2
    libxslt
    libxcrypt
    glibc
    # for weasyprint/pdf generation
    pango
    cairo
    gdk-pixbuf
    glib
    harfbuzz
    fontconfig
    freetype
    file
    # for playwright/chromium (bundled headless-shell)
    nspr # libnspr4
    nss # libnss3, libnssutil3
    atk # libatk-1.0
    at-spi2-atk # libatk-bridge-2.0
    at-spi2-core # libatspi
    dbus # libdbus-1
    expat # libexpat
    libxkbcommon # libxkbcommon
    alsa-lib # libasound
    systemd # libudev
    libgbm # libgbm  (older nixpkgs: use `mesa` instead)
    libx11 # libX11
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxrandr
    libxcb
    # commonly dlopen'd at runtime (not in ldd, but Chromium needs them)
    cups # libcups
    libdrm # libdrm
    libxshmfence
    libxrender
    libxtst
    libxi
    libxcursor
    libxscrnsaver
  ];

  # mutableUsers=true: passwords are not declared in this repo. The trade-off:
  # this repo no longer owns user state end-to-end — passwords persist in
  # /etc/shadow across rebuilds and won't follow a `nixos-rebuild` to a fresh
  # disk. SSH keys, groups, shell, and home dir are still declarative below.
  users.mutableUsers = true;
  users.users.rvo = {
    isNormalUser = true;
    description = "rvo";
    extraGroups = [
      "wheel"
      "input"
      "video"
    ];
    shell = pkgs.fish;
    # TODO: rotate to an ed25519 key (RSA is deprecated and the host label
    # `roland@pwrbox` leaks an internal hostname). Swap to a fresh
    # `ssh-ed25519 ...` line and drop the trailing comment.
    openssh.authorizedKeys.keys = [
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQDUigaGiHUDe2sJgGQfx/GFf5pVgNJJCZClwC63LStY2gadNiyI3ehMpoNvDIT2EEJMqsRuVL7NIGYFhj3FVArhf7v0SGhSn/Xp8Rwa2s38lBsoaOf1z5CDp4DxE0VNcGN3wBkw4vfMZAgQbCgQuRoCJ7yTxduFrKgXRJmHcu2S/iXYCEltV5Vkh5HfypW+iPGPEY1Tf8CS89XbmgXOxO+WWb50eIf2Yzy/rwbD7Ur8JEjsNpp8fIPiIY1/r5ADEhh0vManLWEQRVkxmOZ3GvRU0Md5ZfFEAU6kMhrNXWpBWyo0uQQbJAetASf1jI49YTWLl6TKZCbzZbqXasOk/7uJ roland@pwrbox"
    ];
  };

  # General sudo requires a password (defense in depth — a hijacked session
  # can't escalate without it), with NOPASSWD exemptions for specific commands.
  #
  # `nh os switch` still prompts: it elevates on
  # `<store-path>/bin/switch-to-configuration`, which changes every build, and
  # NOPASSWD on /nix/store/* would be a trivial root escalation. The
  # nixos-rebuild rule below is the rescue path for when nh is what broke.
  security.sudo.extraRules = [
    {
      users = [ "rvo" ];
      commands = [
        {
          command = "/run/current-system/sw/bin/nixos-rebuild";
          options = [
            "NOPASSWD"
            "SETENV"
          ];
        }
        {
          command = "/run/current-system/sw/bin/reboot";
          options = [ "NOPASSWD" ];
        }
        {
          command = "/run/current-system/sw/bin/shutdown";
          options = [ "NOPASSWD" ];
        }
        {
          command = "/run/current-system/sw/bin/poweroff";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];

  # System-level fish enable so vendor completions install correctly.
  # Per-user fish config lives in home/fish.nix.
  programs.fish.enable = true;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
      KbdInteractiveAuthentication = false;
      # Permit agent forwarding so a VM can use keys forwarded from the laptop
      # (equals the OpenSSH default; set explicitly to document intent).
      AllowAgentForwarding = true;
    };
  };

  # Container runtime is not chosen here — each host imports exactly one of
  # modules/virtualisation/{podman,docker}.nix. base.nix stays runtime-agnostic.

  networking.useDHCP = lib.mkDefault true;
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 22 ];
  };

  time.timeZone = lib.mkDefault "UTC";
  i18n.defaultLocale = "en_US.UTF-8";
  # German keyboard. Two independent worlds need setting:
  #   - console.keyMap        → the TTY / virtual console.
  #   - services.xserver.xkb  → the canonical XKB layout (needs no X server).
  # NOTE: the niri module does NOT read services.xserver.xkb — a Wayland
  # session only picks up the layout via libxkbcommon's XKB_DEFAULT_LAYOUT
  # env var, which modules/desktop/niri.nix exports from this value. Without
  # that a GUI session falls back to "us" even though the console is "de".
  console.keyMap = "de";
  services.xserver.xkb.layout = "de";

  environment.systemPackages = with pkgs; [
    git
    curl
    wget
    htop
    tmux
    rsync
    file
    unzip
    dysk
    btop
    ncdu
    atuin
    pciutils

    # Playwright browser for project dev servers.
    ungoogled-chromium

    # Ghostty's terminfo entry, for SSH *into* this box from a Ghostty
    # terminal. Ghostty sets TERM=xterm-ghostty and points TERMINFO at its own
    # store path, which is what makes it work locally — but TERM travels over
    # SSH and TERMINFO does not, so the remote looks up an entry it has never
    # heard of. ncurses' bundled database does not carry it. The result is a
    # session where clear/tput fail and every full-screen program (nvim, tmux,
    # htop, less) is subtly or completely broken.
    #
    # This is the `terminfo` output only: one 5KB file, no dependencies. The
    # `out` output (the actual terminal) is a GUI app and has no business on a
    # headless VM — and installing it would not help anyway, since
    # `meta.outputsToInstall` is just [ "out" ], so `pkgs.ghostty` never brings
    # the terminfo along. That is also why home/gui.nix's `pkgs.ghostty` does
    # not cover this.
    #
    # It lands in /run/current-system/sw/share/terminfo, which NixOS already
    # has in TERMINFO_DIRS. In base.nix rather than one host because every host
    # here is something we SSH into.
    ghostty.terminfo
  ];
}
