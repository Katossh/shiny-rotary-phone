_:

{
  # Direct network access only. VPN/proxy clients live in the next layer so
  # the workstation never needs a local proxy just to establish connectivity.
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
