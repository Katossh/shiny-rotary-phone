{
  inputs,
  pkgs,
  workstationUsername,
  ...
}:

let
  # Keep the Hermes Nix install stamp aligned with the pinned v1.0.7 source.
  hermesPackage = inputs.hermes-agent.packages.${pkgs.system}.default.override {
    version = "1.0.7";
  };

  # DSH is packaged with a fixed npm dependency lock and integrity hashes.
  # Its Nix package applies the upstream Node builtin-loader compatibility patch.
  dsh = pkgs.callPackage ../pkgs/dsh { };
in
{
  imports = [
    inputs.hermes-agent.homeManagerModules.default
    ./preferences.nix
    ./deepcool-digital.nix
    ./gtk.nix
    ./niri.nix
    ./niri-layout-presets.nix
    ./noctalia.nix
    ./terminal-dotfiles.nix
    ./containers.nix
  ];

  home = {
    username = workstationUsername;
    homeDirectory = "/home/${workstationUsername}";
    stateVersion = "26.05";

    packages = with pkgs; [
      brightnessctl
      vesktop
      grim
      hyprpicker
      playerctl
      pavucontrol
      slurp
      telegram-desktop
      tor-browser
      localsend
      kalker
      wl-clipboard
      opencode-desktop

      # DeepSeek Harness CLI. Its native require-builtin probe rejects the
      # machine-code shape emitted by Nixpkgs-built Node.js (GCC 16). Run the
      # official Node.js binary unmodified inside a FHS compatibility env.
      dsh

      # Copy the declarative Russia-direct routing rules to the Wayland
      # clipboard for import through v2rayN's Routing Settings UI.
      (writeShellScriptBin "v2rayn-ru-routing" ''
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
      '')
    ];

    file = {
      "Pictures/Screenshots/.keep".text = "";

      # v2rayN keeps core and rule assets in each user's data directory even
      # though the GUI and Xray packages are installed system-wide. Link the
      # Nix-store artifacts into the per-user paths required by v2rayN.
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

      # v2rayN stores active routing profiles in its own database. This
      # declarative JSON is the import source, not a replacement for that DB.
      ".config/v2rayN/routing-ru.json".source = ./v2rayn/routing-ru.json;
    };

  };

  # Hermes' CLI and Desktop are installed declaratively, but its runtime
  # configuration and state remain user-managed under ~/.hermes. Deliberately
  # do not enable services.hermes-agent: that module writes config.yaml and a
  # .managed marker, preventing normal Hermes CLI config edits.

  programs = {
    yazi = {
      enable = true;
      enableZshIntegration = true;
    };

    gh.enable = true;

    # Install the OpenCode 2 terminal coding agent from the pinned Nixpkgs input.
    opencode.enable = true;

    # Install the pinned Hermes CLI and native Desktop GUI. The package is
    # still managed by Nix, while ~/.hermes/config.yaml and runtime state are
    # left to Hermes itself.
    hermes-agent = {
      enable = true;
      # Upstream still stamps Nix builds as 0.0.0; keep the install stamp
      # aligned with the v1.0.7 source so requires_hermes checks work.
      package = hermesPackage;
      desktop.enable = true;
    };

    # Use Nixpkgs' rust-analyzer wrapper, which supplies the matching Rust
    # standard-library sources through RUST_SRC_PATH. Zed otherwise may download
    # its own server binary, which does not know about Nix's separate rust-src.
    zed-editor = {
      enable = true;
      package = null; # Zed itself is installed system-wide by the NixOS module.
      userSettings.lsp."rust-analyzer".binary.path = "${pkgs.rust-analyzer}/bin/rust-analyzer";
    };
  };

  xdg = {
    userDirs = {
      enable = true;
      createDirectories = true;
    };

    mimeApps = {
      enable = true;
      defaultApplications = {
        # Web pages and URL schemes.
        "text/html" = [ "firefox.desktop" ];
        "application/xhtml+xml" = [ "firefox.desktop" ];
        "x-scheme-handler/http" = [ "firefox.desktop" ];
        "x-scheme-handler/https" = [ "firefox.desktop" ];
        "x-scheme-handler/about" = [ "firefox.desktop" ];
        "x-scheme-handler/unknown" = [ "firefox.desktop" ];

        # File manager.
        "inode/directory" = [ "org.kde.dolphin.desktop" ];
        "application/x-gnome-saved-search" = [ "org.kde.dolphin.desktop" ];
      };
    };
  };
}
