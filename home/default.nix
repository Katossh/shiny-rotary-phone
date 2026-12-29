{
  pkgs,
  workstationUsername,
  ...
}:

{
  imports = [
    ./preferences.nix

    # Layer 2: per-user v2rayN integration and routing helper.
    ./network-bootstrap.nix

    # Layer 3: desktop configuration.
    ./deepcool-digital.nix
    ./gtk.nix
    ./niri.nix
    ./niri-layout-presets.nix
    ./noctalia.nix

    # Layer 5: local workloads.
    ./containers.nix

    # Layer 6: applications and integrations that consume external services.
    ./network-apps.nix
    ./terminal-dotfiles.nix
  ];

  home = {
    username = workstationUsername;
    homeDirectory = "/home/${workstationUsername}";
    stateVersion = "26.05";

    packages = with pkgs; [
      brightnessctl
      grim
      hyprpicker
      playerctl
      pavucontrol
      slurp
      localsend
      kalker
      wl-clipboard
    ];

    file."Pictures/Screenshots/.keep".text = "";
  };

  programs = {
    yazi = {
      enable = true;
      enableZshIntegration = true;
    };

    # Zed itself is local; pin its Rust language server to the Nix-managed
    # rust-analyzer rather than downloading a second copy at runtime.
    zed-editor = {
      enable = true;
      package = null;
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
        "text/html" = [ "firefox.desktop" ];
        "application/xhtml+xml" = [ "firefox.desktop" ];
        "x-scheme-handler/http" = [ "firefox.desktop" ];
        "x-scheme-handler/https" = [ "firefox.desktop" ];
        "x-scheme-handler/about" = [ "firefox.desktop" ];
        "x-scheme-handler/unknown" = [ "firefox.desktop" ];

        "inode/directory" = [ "org.kde.dolphin.desktop" ];
        "application/x-gnome-saved-search" = [ "org.kde.dolphin.desktop" ];
      };
    };
  };
}
