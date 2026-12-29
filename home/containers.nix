{ pkgs, ... }:

{
  # Keep development-oriented containers available through Podman.
  home.sessionVariables = {
    DBX_CONTAINER_MANAGER = "podman";
    PODMAN_COMPOSE_PROVIDER = "${pkgs.podman-compose}/bin/podman-compose";
  };

  home.packages = with pkgs; [
    distrobox
    podman-compose
  ];
}
