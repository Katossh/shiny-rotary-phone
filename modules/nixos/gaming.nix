{ pkgs, ... }:

{
  # Keep Steam Controller udev rules without installing the native Steam client.
  # The host already enables 32-bit graphics and PipeWire support in hardware.nix
  # and audio.nix, which Flatpak Steam needs for Proton games.
  hardware.steam-hardware.enable = true;

  # Install gaming launchers and Steam from Flathub through nix-flatpak.
  services.flatpak = {
    enable = true;
    packages = [
      {
        appId = "moe.launcher.an-anime-game-launcher";
        origin = "flathub";
      }
      {
        appId = "com.valvesoftware.Steam";
        origin = "flathub";
      }
      {
        appId = "com.valvesoftware.Steam.CompatibilityTool.Proton-GE";
        origin = "flathub";
      }
      # This runtime extension supplies Gamescope inside Flatpak Steam.
      # Flatpak resolves the extension's default branch for Steam's runtime.
      {
        # Match Steam's org.freedesktop.Platform 26.08 runtime explicitly.
        appId = "org.freedesktop.Platform.VulkanLayer.gamescope//26.08";
        origin = "flathub";
      }
    ];

    # Allow Flatpak Steam to add the existing native Steam library without
    # exposing the rest of the user's home directory to the sandbox.
    overrides.settings."com.valvesoftware.Steam".Context.filesystems = [
      "xdg-data/Steam"
    ];
  };

  environment.systemPackages = [
    pkgs.osu-lazer-bin
  ];
}
