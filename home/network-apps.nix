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
in
{
  imports = [ inputs.hermes-agent.homeManagerModules.default ];

  home.packages = with pkgs; [
    discord
    telegram-desktop
    tor-browser
    opencode-desktop
    dsh
  ];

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
