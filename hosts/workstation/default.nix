{ config, inputs, ... }:

{
  networking.hostName = "workstation";

  # TPM measured unlocking is optional on reusable hosts and enabled here only
  # because this machine has UEFI Secure Boot, TPM 2.0, and a LUKS2 root.
  security.tpmLuks = {
    enable = true;
    device = "/dev/disk/by-uuid/f898c355-b23c-438e-8520-30129cc9b925";
    entryToken = "nixos";
  };

  # Host-specific build parallelism: this workstation has 12 logical CPU
  # threads. Reusable Nix modules leave this at the Nix default.
  nix.settings.cores = 12;

  # The manually started llama.cpp API is consumed locally by host services.
  # Do not open port 1234 on the Wi-Fi interface; loopback remains available.
  # LocalSend alone is exposed to clients on the home Wi-Fi subnet.
  networking.firewall.extraCommands = ''
    # LocalSend uses TCP for transfers and UDP for LAN device discovery.
    # Permit both only from clients on the home Wi-Fi subnet.
    iptables -A nixos-fw \
      -i wlp7s0 \
      -s 192.168.0.0/24 \
      -p tcp --dport 53317 \
      -j nixos-fw-accept

    iptables -A nixos-fw \
      -i wlp7s0 \
      -s 192.168.0.0/24 \
      -p udp --dport 53317 \
      -j nixos-fw-accept
  '';

  # The single interactive account shared by NixOS and Home Manager.
  starforge.user.username = "katossh";

  # Keep large local model files outside Snapper's /home snapshots. This is
  # an independently mounted nested Btrfs subvolume; snapshots of @home do
  # not include the contents of nested subvolumes.
  fileSystems."/home/${config.starforge.user.username}/models" = {
    device = config.fileSystems."/home".device;
    fsType = "btrfs";
    depends = [ "/home" ];
    options = [
      "subvol=@home/${config.starforge.user.username}/models"
      "nofail"
    ];
  };

  imports = [
    ./hardware-configuration.nix
    ./hardware.nix
    ./displays.nix

    ../../modules/nixos/nixpkgs.nix
    ../../modules/nixos/xray.nix
    ../../modules/nixos/nix.nix
    ../../modules/nixos/boot.nix
    ../../modules/nixos/tpm-luks.nix
    ../../modules/nixos/scheduling.nix
    ../../modules/nixos/locale.nix

    ../../modules/nixos/networking.nix
    ../../modules/nixos/tor.nix
    ../../modules/nixos/security.nix
    ../../modules/nixos/apparmor.nix
    ../../modules/security/bubblewrap
    ../../modules/nixos/usbguard.nix
    ../../modules/nixos/users.nix

    ../../modules/nixos/hardware.nix
    ../../modules/nixos/storage.nix
    ../../modules/nixos/snapshots.nix
    ../../modules/nixos/memory.nix
    ../../modules/nixos/power.nix

    ../../modules/nixos/audio.nix
    ../../modules/nixos/fonts.nix
    ../../modules/nixos/desktop.nix
    ../../modules/nixos/development.nix
    ../../modules/nixos/media.nix
    ../../modules/nixos/gaming.nix
    ../../modules/nixos/terminal.nix
    ../../modules/nixos/containers.nix
    ../../modules/nixos/virtualisation.nix
    ../../modules/nixos/network-tools.nix
    ../../modules/nixos/observability.nix
  ];

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "hm-backup";

    extraSpecialArgs = {
      inherit inputs;
      workstationUsername = config.starforge.user.username;
    };

    users.${config.starforge.user.username} = import ../../home;
  };

  # Preserve compatibility defaults from the original installation.
  system.stateVersion = "26.05";
}
