{ pkgs, ... }:

let
  nixcfg = pkgs.writeShellApplication {
    name = "nixcfg";
    runtimeInputs = with pkgs; [
      amdgpu_top
      btrfs-progs
      coreutils
      diffutils
      findutils
      gawk
      gnugrep
      git
      inetutils
      jq
      lm_sensors
      nix
      nixfmt
      procps
      systemd
      smartmontools
      util-linux
    ];
    text = builtins.readFile ../../scripts/nixcfg.sh;
  };
in
{
  environment.systemPackages = [ nixcfg ];
}
