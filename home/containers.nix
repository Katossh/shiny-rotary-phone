{ pkgs, ... }:

let
  archGaming = pkgs.writeShellApplication {
    name = "arch-gaming";
    runtimeInputs = [
      pkgs.podman
      pkgs.coreutils
      pkgs.sudo
      pkgs.acl
    ];
    text = ''
      export ARCH_GAMING_CONTAINERFILE="${../containers/arch-gaming/Containerfile}"
      export ARCH_GAMING_CONTEXT="${../containers/arch-gaming}"
      export ARCH_GAMING_SETFACL="${pkgs.acl}/bin/setfacl"
      ${builtins.readFile ./scripts/arch-gaming.sh}
    '';
  };
in
{
  # Distrobox remains available for development-oriented containers. The
  # gaming environment deliberately uses plain Podman instead: Distrobox
  # automatically integrates host paths and desktop services.
  home.sessionVariables = {
    DBX_CONTAINER_MANAGER = "podman";
    PODMAN_COMPOSE_PROVIDER = "${pkgs.podman-compose}/bin/podman-compose";
  };

  home.packages = with pkgs; [
    distrobox
    podman-compose
    archGaming
  ];
}
