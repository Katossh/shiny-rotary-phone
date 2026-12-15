{ pkgs, ... }:

{
  # Podman is the primary OCI runtime. The Docker alias is CLI compatibility
  # only; do not expose a rootful Docker-compatible API socket by default.
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;

    # Enable service-name DNS on the default bridge network for Compose stacks.
    defaultNetwork.settings.dns_enabled = true;

    # crun is required for Podman's keep-groups device-access mode.
    extraRuntimes = [
      pkgs.runc
      pkgs.crun
    ];
  };

  # A separate unprivileged account owns the gaming container's Podman storage.
  # It has no login password and no access to the workstation user's HOME.
  users = {
    groups.arch-gaming = { };
    groups.render = { };

    users.arch-gaming = {
      isNormalUser = true;
      hashedPassword = "!";
      group = "arch-gaming";
      home = "/var/lib/arch-gaming";
      createHome = true;
      homeMode = "0700";
      shell = pkgs.bash;
      autoSubUidGidRange = true;
      linger = true;
      extraGroups = [ "render" ];
      description = "Dedicated rootless Podman account for isolated gaming";
    };
  };

  # The Podman package ships this rootless user unit. It starts containers
  # whose restart policy is "always" or "unless-stopped" after each boot.
  systemd.user.services.podman-restart.wantedBy = [ "default.target" ];
}
