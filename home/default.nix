{
  inputs,
  pkgs,
  starforgeUsername,
  ...
}:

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
    username = starforgeUsername;
    homeDirectory = "/home/${starforgeUsername}";
    stateVersion = "26.05";

    packages = with pkgs; [
      brightnessctl
      discord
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

      # DeepSeek Harness CLI. It requires Node.js >= 26.13.1; keep its
      # runtime independent of the workstation's default Node.js version.
      (writeShellApplication {
        name = "dsh";
        runtimeInputs = [ nodejs_26 ];
        text = ''
          exec npx --yes @deepseek-ai/dsh@0.3.0-rc.2 "$@"
        '';
      })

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

  programs = {
    yazi = {
      enable = true;
      enableZshIntegration = true;
    };

    gh.enable = true;

    # Install the OpenCode 2 terminal coding agent from the pinned Nixpkgs input.
    opencode.enable = true;

    # Install Hermes Agent's CLI without enabling its gateway service.
    hermes-agent.enable = true;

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
