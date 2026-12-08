{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  wrapGAppsHook3,
  webkitgtk_4_1,
  gtk3,
  libsoup_3,
  glib,
  glib-networking,
  openssl,
  systemd,
  dbus,
  fontconfig,
  libxcb,
  libayatana-appindicator,
}:

# OpenDeck (https://github.com/nekename/OpenDeck): Stream Deck software that
# runs Elgato SDK plugins.
#
# Not in nixpkgs, and a source build means vendoring Deno's npm deps on top of
# Cargo's, so this repackages the upstream .deb instead. The binary is a plain
# Tauri app; autoPatchelf covers its direct libraries.
#
# The bundled starter-pack plugin has to stay at lib/opendeck: Tauri looks for
# resources in ../lib/<name> relative to the executable.
#
# libayatana-appindicator is dlopen'd for the tray icon, so autoPatchelf cannot
# see it; it goes on LD_LIBRARY_PATH through the wrapper.
#
# The udev rules in the .deb are installed too, but only take effect when the
# package is in services.udev.packages (see modules/opendeck.nix).
stdenv.mkDerivation rec {
  pname = "opendeck";
  version = "2.14.3";

  src = fetchurl {
    url = "https://github.com/nekename/OpenDeck/releases/download/v${version}/opendeck_${version}_amd64.deb";
    hash = "sha256-Q2A2Qk05ztc1EFdSDFZGaejcGvbQHHL6F2PHshpSjXw=";
  };

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    wrapGAppsHook3
  ];

  buildInputs = [
    webkitgtk_4_1
    gtk3
    libsoup_3
    glib
    # GIO's TLS backend. WebKitGTK fetches over libsoup, which gets HTTPS from
    # GIO modules; wrapGAppsHook3 adds this one to GIO_EXTRA_MODULES only when
    # it is a build input. Without it every https request in the UI fails, and
    # the Plugins tab sits at "Loading open-source plugin list..." for good.
    glib-networking
    openssl
    systemd # libudev
    dbus
    fontconfig
    libxcb
    stdenv.cc.cc.lib # libgcc_s
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r usr/* $out/
    install -Dm644 etc/udev/rules.d/40-streamdeck.rules \
      $out/lib/udev/rules.d/40-streamdeck.rules
    runHook postInstall
  '';

  preFixup = ''
    gappsWrapperArgs+=(
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ libayatana-appindicator ]}
    )
  '';

  meta = {
    description = "Stream Deck software with support for Elgato SDK plugins";
    homepage = "https://github.com/nekename/OpenDeck";
    license = lib.licenses.gpl3Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "opendeck";
  };
}
