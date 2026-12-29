{ lib, ... }:

{
  # Package licensing is a global Nixpkgs evaluation policy, not a property
  # Default-deny unfree Nixpkgs packages. The sole explicit exception is
  # osu-lazer-bin: its application code is MIT-licensed, but bundled assets
  # include CC-BY-NC content. Steam is installed separately as a Flatpak.
  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "osu-lazer-bin"
    ];
}
