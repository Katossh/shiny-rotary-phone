# Tor SOCKS5 proxy

The workstation runs Tor as a system service and exposes SOCKS5 on `127.0.0.1:9050`. It uses WebTunnel bridges only. Tor does not proxy general system traffic or expose a LAN listener; applications must opt in.

## Configure bridges

Bridge lines are local-only and are not stored in Git or the Nix store. On first activation, the system creates `/etc/tor/bridges.conf`.

Get WebTunnel bridges from the [Tor Project](https://bridges.torproject.org/options/), then add the supplied parameters to the file, prefixing each line with `Bridge ` unless it already has that prefix:

```sh
sudoedit /etc/tor/bridges.conf
sudo systemctl restart tor.service
```

Do not publish bridge lines. An empty file means Tor cannot bootstrap through a bridge.

## Verify

```sh
systemctl status tor.service
journalctl -u tor.service -b --no-pager -n 80
ss -lnt 'sport = :9050'
curl --socks5-hostname 127.0.0.1:9050 https://check.torproject.org/api/ip
```

A successful API response reports `"IsTor": true`. If bootstrap fails, check the journal and replace unreachable bridges.

## Use

Set an application's proxy to SOCKS5, host `127.0.0.1`, port `9050`. For CLI tools, use remote DNS resolution (for example, curl's `--socks5-hostname` or a `socks5h://` URL).

Keep the listener bound to loopback. Binding it to `0.0.0.0` would expose an unauthenticated proxy to the LAN.

After changing the NixOS configuration:

```sh
nixcfg check
nixcfg switch
```
