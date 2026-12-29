# System layers

The workstation is organised from boot-critical foundations to optional external integrations.

| Layer | Contents | Failure policy |
|---|---|---|
| 0. Foundation | Boot, kernel, filesystems, identity, security and recovery | Must boot and remain locally manageable |
| 1. Core connectivity | NetworkManager, DHCP, DNS, routing and firewall | Must work without a proxy, VPN or vendor service |
| 2. DPI bootstrap | v2rayN, Xray, AmneziaVPN, TUN and the Tor client service | Available as early as possible to restore access to restricted resources |
| 3. Desktop | Wayland, Niri, audio, fonts, portals and local desktop essentials | Must not require ordinary online applications |
| 4. Productivity | Editors, compilers, terminal and local utilities | Individual tools may be omitted |
| 5. Local workloads | Containers, virtualisation, gaming, media and specialist local tools | Optional; must not affect boot or core connectivity |
| 6. External integrations | Discord, Telegram, Tor Browser, OpenCode, Hermes, DeepSeek Harness, GitHub CLI and terminal-dotfiles | Last; unavailable endpoints must not be treated as core infrastructure |

## Dependency rules

- Lower layers must not depend on higher layers.
- Layer 1 provides direct connectivity. It must not assume a particular VPN, proxy, CDN or vendor API is reachable.
- Layer 2 exists specifically to restore access when ordinary routes are restricted. It must not become a prerequisite for direct connectivity or local recovery.
- Do not export a global proxy that assumes a local v2rayN listener is already running. Applications may use an explicitly configured proxy after the user starts it.
- A failed external application or API must not prevent the base OS or desktop from starting.
- Keep network bootstrap tooling separate from applications that merely consume external connectivity.

## Nix deployment semantics and current limits

The import order in the host profile reflects dependency priority; it is not a promise that Nix evaluates or downloads each layer sequentially. Nix evaluates the selected configuration and builds its complete closure. A source-fetch failure in layer 2 can therefore still fail the overall rebuild, just as a source-fetch failure in layer 6 can.

This change moves the DPI bootstrap packages and their Home Manager integration into layer 2, ahead of the desktop and external applications. It also removes the unconditional system-wide SOCKS proxy. It does **not** yet make each layer an independently switchable NixOS generation.

The root flake.nix still resolves all declared inputs before evaluating the workstation, including Home Manager, Noctalia, Hermes Agent, nix-flatpak and terminal-dotfiles. Some of those inputs are hosted on GitHub. AmneziaVPN's pinned source is also currently fetched from GitHub. Moving these packages earlier does not provide source-host failover when those hosts are already blocked.

For reliable recovery after a hosting outage, the critical layer-2 sources and their build outputs need an independently reachable mirror or trusted binary cache, and a known-good closure must remain available locally. Those mirrors must be verified and maintained; this repository does not currently have verified alternate upstreams for every layer-2 source. The next architectural step is a standalone bootstrap flake/profile that does not resolve optional application inputs.
