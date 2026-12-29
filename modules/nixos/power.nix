_:

{
  # No persistent swap/resume target is configured. zram alone cannot provide
  # a hibernation image, so disable hibernation-related sleep modes explicitly.
  environment.etc."systemd/sleep.conf.d/20-nixos.conf".text = ''
    [Sleep]
    AllowHibernation=no
    AllowHybridSleep=no
    AllowSuspendThenHibernate=no
  '';

  # The physical power key must shut the workstation down. Do not let ordinary
  # shutdown/sleep inhibitors override this action; low-level handle-power-key
  # inhibitors are still controlled by the application that acquires them.
  services = {
    logind.settings.Login = {
      HandlePowerKey = "poweroff";
      PowerKeyIgnoreInhibited = "yes";
    };
    upower.enable = true;
    power-profiles-daemon.enable = true;
  };
}
