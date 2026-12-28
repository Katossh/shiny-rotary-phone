{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  wrapGAppsHook3,
  alsa-lib,
  dbus,
  fontconfig,
  glib-networking,
  gsettings-desktop-schemas,
  gst_all_1,
  gtk3,
  libGL,
  libx11,
  libxkbcommon,
  libxcursor,
  libxi,
  libxrandr,
  openssl,
  pulseaudio,
  sqlite,
  vulkan-loader,
  wayland,
  webkitgtk_4_1,
}:

stdenv.mkDerivation rec {
  pname = "aeri";
  version = "0.5.1";

  # Official x86_64 Linux release archive. Keep the version and SHA-256 in sync.
  src = fetchurl {
    url = "https://github.com/grapedjuice/aeri/releases/download/v${version}/aeri-${version}-linux-x86_64.tar.gz";
    hash = "sha256-D/gK211KZ1p4mf4yXfPEmFSdJbOdpRs2JISy2kK/Dk8=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    wrapGAppsHook3
  ];

  # Match the runtime dependencies in Aeri's upstream Nix package.
  buildInputs = [
    alsa-lib
    dbus
    fontconfig
    glib-networking
    gsettings-desktop-schemas
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gtk3
    libGL
    libx11
    libxkbcommon
    libxcursor
    libxi
    libxrandr
    openssl
    sqlite
    vulkan-loader
    wayland
    webkitgtk_4_1
  ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    appDir="$(dirname "$(find . -type f -name ytm-rs -print -quit)")"
    test -x "$appDir/ytm-rs"

    install -Dm755 "$appDir/ytm-rs" "$out/bin/ytm-rs"
    install -Dm644 "$appDir/ytm-rs.desktop" \
      "$out/share/applications/ytm-rs.desktop"
    install -Dm644 "$appDir/ytm-rs.png" \
      "$out/share/icons/hicolor/256x256/apps/ytm-rs.png"

    runHook postInstall
  '';

  # These libraries are also loaded at runtime, so they may not appear in
  # the executable's DT_NEEDED list. GStreamer plugins are added by the GApps hook.
  preFixup = ''
    gappsWrapperArgs+=(
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath [
          libGL
          libx11
          libxkbcommon
          libxcursor
          libxi
          libxrandr
          vulkan-loader
          wayland
        ]
      }"
      --suffix PATH : "${lib.makeBinPath [ pulseaudio ]}"
    )
  '';

  meta = {
    description = "Aeri, a native YouTube Music client";
    homepage = "https://aerimusic.app/";
    license = lib.licenses.gpl3Only;
    mainProgram = "ytm-rs";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
