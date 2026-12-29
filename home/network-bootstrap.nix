{
  pkgs,
  ...
}:

let
  v2raynRouting = pkgs.writeShellScriptBin "v2rayn-ru-routing" ''
    set -euo pipefail

    rules_file="''${XDG_CONFIG_HOME:-$HOME/.config}/v2rayN/routing-ru.json"
    if [[ ! -r "$rules_file" ]]; then
      printf 'v2rayn-ru-routing: rules file not found: %s\n' "$rules_file" >&2
      exit 1
    fi

    if [[ -z "''${WAYLAND_DISPLAY:-}" ]]; then
      printf '%s\n' "v2rayn-ru-routing: run this command inside the Wayland session." >&2
      exit 1
    fi

    ${pkgs.wl-clipboard}/bin/wl-copy < "$rules_file"
    printf '%s\n' "Copied Russia-direct routing rules. Import them in v2rayN → Routing Settings."
  '';
in
{
  # Per-user integration for the system-wide layer-2 v2rayN/Xray packages.
  home.packages = [ v2raynRouting ];

  home.file = {
    ".local/share/v2rayN/bin/xray/xray" = {
      source = "${pkgs.xray}/bin/xray";
      force = true;
    };
    ".local/share/v2rayN/bin/geoip.dat" = {
      source = "${pkgs.v2ray-rules-dat}/share/v2ray/geoip.dat";
      force = true;
    };
    ".local/share/v2rayN/bin/geosite.dat" = {
      source = "${pkgs.v2ray-rules-dat}/share/v2ray/geosite.dat";
      force = true;
    };
    ".config/v2rayN/routing-ru.json".source = ./v2rayn/routing-ru.json;
  };
}
