{ lib, ... }:

{
  # Package licensing is a global Nixpkgs evaluation policy, not a property
  # of the development toolchain. Only Steam and osu! remain unfree here.
  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "osu-lazer-bin"
      "steam"
      "steam-original"
      "steam-run"
      "steam-unwrapped"
    ];
}
