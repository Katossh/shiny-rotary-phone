{ pkgs, ... }:

{
  programs = {
    niri.enable = true;

    firefox = {
      enable = true;
      # Keep the unmodified Nixpkgs package so CI and workstations can use
      # the upstream binary cache instead of rebuilding Firefox from source.
      # Firefox implements PRIMARY-selection paste itself on Linux.
      preferences."middlemouse.paste" = false;
    };
  };

  # Pass rapid mouse button transitions through to the compositor instead of
  # letting libinput's mechanical debounce filter suppress them. This also
  # exposes genuine switch chatter from worn buttons.
  environment.etc."libinput/local-overrides.quirks".text = ''
    [Disable mouse button debouncing]
    MatchUdevType=mouse
    ModelBouncingKeys=1
  '';

  # Install desktop applications and the proxy client system-wide. v2rayN
  # keeps profiles in each user's data directory; Home Manager only links the
  # system-installed Xray core and its asset databases into v2rayN's expected
  # per-user lookup paths.
  environment.systemPackages = [
    pkgs.v2rayn
    pkgs.xray
    pkgs.blender
    pkgs.chromium
    pkgs.kdePackages.dolphin
    pkgs.seahorse
    pkgs.xwayland-satellite
  ];

  # Keep the system XKB map aligned with Niri's Wayland keyboard configuration.
  services = {
    xserver.xkb = {
      layout = "us,ru";
      options = "grp:alt_shift_toggle";
    };

    gnome.gnome-keyring.enable = true;

    greetd = {
      enable = true;
      settings.default_session = {
        command = "${pkgs.tuigreet}/bin/tuigreet --time --cmd niri-session";
        user = "greeter";
      };
    };
  };

  xdg.portal = {
    enable = true;
    xdgOpenUsePortal = true;

    extraPortals = [
      pkgs.xdg-desktop-portal-gnome
      pkgs.xdg-desktop-portal-gtk
    ];

    config = {
      niri = {
        default = [
          "gnome"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
        "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
      };

      common.default = [ "gtk" ];
    };
  };
}
