{
  inputs,
  pkgs,
  ...
}:

let
  # Keep the Hermes Nix install stamp aligned with the pinned v1.0.7 source.
  hermesPackage = inputs.hermes-agent.packages.${pkgs.system}.default.override {
    version = "1.0.7";
  };

  # DeepSeek Harness currently needs the upstream Node binary unchanged.
  dshNode = pkgs.stdenvNoCC.mkDerivation {
    pname = "dsh-nodejs";
    version = "26.15.0";

    src = pkgs.fetchurl {
      url = "https://nodejs.org/dist/v26.15.0/node-v26.15.0-linux-x64.tar.xz";
      hash = "sha256-jMouemfo59Ibp5KWOLGMWtHHejIpwRBbaH3RUit8P8Y=";
    };

    nativeBuildInputs = [
      pkgs.gnutar
      pkgs.xz
    ];
    dontUnpack = true;
    dontPatchELF = true;
    dontPatchShebangs = true;
    dontStrip = true;

    installPhase = ''
      mkdir -p "$out"
      tar -xJf "$src" --strip-components=1 -C "$out"
    '';

    meta = {
      description = "Official Node.js runtime for DeepSeek Harness";
      homepage = "https://nodejs.org/";
      license = pkgs.lib.licenses.mit;
      platforms = [ "x86_64-linux" ];
    };
  };

  dshNodeRuntime = pkgs.buildFHSEnv {
    name = "dsh-node-runtime";
    targetPkgs = _: [
      dshNode
      pkgs.cacert
      pkgs.xdg-utils
    ];
    runScript = "${dshNode}/bin/npx";
  };

  dsh = pkgs.writeShellScriptBin "dsh" ''
    exec ${dshNodeRuntime}/bin/dsh-node-runtime --yes @deepseek-ai/dsh@0.3.0-rc.2 "$@"
  '';

  v2raynRouting = pkgs.writeShellScriptBin "v2rayn-ru-routing" ''
    set -euo pipefail

    rules_file="''${XDG_CONFIG_HOME:-$HOME/.config}/v2rayN/routing-ru.json"
    if [[ ! -r "$rules_file" ]]; then
      printf 'v2rayn-ru-routing: rules file not found: %s\n' "$rules_file" >&2
      exit 1
    fi

    if [[ -z "''${WAYLAND_DISPLAY:-}" ]]; then
      printf '%s\n' "v2rayn-ru-routing: run this command inside the Wayland session." >&2
      exit 1
    fi

    ${pkgs.wl-clipboard}/bin/wl-copy < "$rules_file"
    printf '%s\n' "Copied Russia-direct routing rules. Import them in v2rayN → Routing Settings."
  '';
in
{
  imports = [ inputs.hermes-agent.homeManagerModules.default ];

  home.packages = with pkgs; [
    discord
    telegram-desktop
    tor-browser
    opencode-desktop
    dsh
    v2raynRouting
  ];

  home.file = {
    # v2rayN resolves its Xray core and geo databases from per-user paths.
    ".local/share/v2rayN/bin/xray/xray" = {
      source = "${pkgs.xray}/bin/xray";
      force = true;
    };
    ".local/share/v2rayN/bin/geoip.dat" = {
      source = "${pkgs.v2ray-rules-dat}/share/v2ray/geoip.dat";
      force = true;
    };
    ".local/share/v2rayN/bin/geosite.dat" = {
      source = "${pkgs.v2ray-rules-dat}/share/v2ray/geosite.dat";
      force = true;
    };
    ".config/v2rayN/routing-ru.json".source = ./v2rayn/routing-ru.json;
  };

  programs = {
    gh.enable = true;
    opencode.enable = true;

    # Keep Hermes runtime configuration user-managed under ~/.hermes.
    hermes-agent = {
      enable = true;
      package = hermesPackage;
      desktop.enable = true;
    };
  };
}
