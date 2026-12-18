{ inputs, ... }:

{
  imports = [ inputs.claude-desktop.nixosModules.default ];

  # The Desktop app's Code tab downloads a generic Linux agent executable for
  # local sessions. nix-ld provides the dynamic loader and common libraries
  # expected by that upstream binary on NixOS.
  programs.nix-ld.enable = true;

  programs.claude-desktop.enable = true;
}
