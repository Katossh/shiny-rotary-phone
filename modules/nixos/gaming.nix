{ pkgs, ... }:

{
  # Steam's NixOS module also enables 32-bit graphics support for Proton.
  programs.steam.enable = true;

  # Install AAGL from Flathub instead of the NixOS AppImage package.
  services.flatpak = {
    enable = true;
    packages = [
      {
        appId = "moe.launcher.an-anime-game-launcher";
        origin = "flathub";
      }
    ];
  };

  environment.systemPackages = [
    pkgs.osu-lazer-bin
  ];
}
