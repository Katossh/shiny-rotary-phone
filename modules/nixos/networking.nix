{ ... }:

{
  # This module is deliberately limited to the network stack required by the
  # workstation itself. VPN/proxy clients and their remote sources live in the
  # final, non-essential network-clients layer.
  networking = {
    networkmanager = {
      enable = true;

      # Disable Wi-Fi power saving for more consistent responsiveness.
      wifi.powersave = false;
    };

    firewall = {
      enable = true;
      allowedTCPPorts = [ ];
      allowedUDPPorts = [ ];
    };
  };

  services.openssh.enable = false;
}
