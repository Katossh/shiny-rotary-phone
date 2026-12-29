# System layers

The host profile is ordered from boot-critical foundations to optional integrations.

| Layer | Contents | Target failure policy |
|---|---|---|
| 0. Foundation | Boot, kernel, filesystems, identity, recovery, security | Must boot and remain locally manageable |
| 1. Core services | systemd, Nix, users, hardware, basic networking and firewall | Must work without external services |
| 2. Desktop | Wayland, Niri, audio, fonts, portals and local desktop essentials | Must start without online clients |
| 3. Productivity | Editors, compilers, terminal and local utilities | Individual tools may be omitted |
| 4. Local workloads | Containers, virtualisation, gaming and local media/network tools | Optional; must not affect boot or desktop |
| 5. Network clients | VPN/proxy clients, Tor, Discord, Telegram, circumvention browsers and remote AI/API clients | Last; unavailable endpoints must not be treated as core infrastructure |

## Rules (target architecture)

- Lower layers must not depend on higher layers.
- Basic networking means interfaces, DHCP, DNS, routing and firewall—not a particular VPN, proxy, CDN or vendor API.
- No global proxy is assumed to exist at boot. Applications can use a proxy only after the user starts and configures one.
- A failed optional client or endpoint must not stop the base OS or desktop from starting.
- Remote downloads and integrations belong at the end of the deployment sequence and should degrade to a warning where possible.

## Current boundary

The NixOS module and Home Manager files now group proxy/VPN clients and DPI-sensitive applications in the final layer. This is currently a logical separation only: those packages are still part of the default system/Home Manager closure, so a blocked source can still stop a rebuild.

One important limitation remains: Nix resolves every input declared in the root flake.nix before evaluating the profile. Inputs such as Home Manager, Noctalia, Hermes Agent, nix-flatpak and terminal-dotfiles can therefore still make evaluation depend on GitHub availability even when their applications are in the final module layer. The next isolation step is to make the final layer independently selectable, then reduce the root flake to the minimum bootable set and move optional flake inputs behind separately selected profiles. Do not mistake module ordering for complete network isolation.
