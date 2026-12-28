{ pkgs, ... }:

let
  aeri = pkgs.callPackage ./packages/aeri.nix { };
in
{
  # Media playback and downloading are user-facing media tools, not part of
  # the compiler/debugger/toolchain module.
  environment.systemPackages = [
    pkgs.mpv
    pkgs.yt-dlp
    aeri
  ];
}
