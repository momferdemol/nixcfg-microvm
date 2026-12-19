# Proposal

## Why

The site has Jellyfin reachable only by its DHCP lease address, with no DNS name, reverse proxy, or TLS. The LAN also has a single node-local unbound instance on hp1, which is a single point of failure for local DNS names. A two-node edge gives `app.d35c.net` a stable HTTPS entry point and keeps DNS and reverse proxy available when either host is down, without making Jellyfin itself redundant.

## What Changes

- Replace the scalar `site.app` address with a structured app-edge definition that owns the `app.d35c.net` domain, VIP `192.168.10.16`, proxy management addresses `192.168.10.18`/`192.168.10.19`, and the `jellyfin` upstream `192.168.10.23:8096`.
- Enable the existing unbound role on both hp1 and hp2 with the same `app.d35c.net` redirect zone, resolving `app.d35c.net` and its subdomains to the VIP. Client resolver cutover remains manual and external.
- Add a host-agnostic `proxy` guest declared on both hp1 and hp2 with unique MACs. Each runs keepalived unicast VRRP and Caddy with persistent `/var` state, obtaining DHCP-reserved management addresses `.18` and `.19`.
- Move `.16` as a floating VRRP virtual address between the two proxy guests; the master serves traffic and Caddy health is tracked for failover.
- Build Caddy with the Route53 DNS provider and terminate wildcard TLS for `*.app.d35c.net` using ACME DNS-01. Route `jellyfin.app.d35c.net` to `192.168.10.23:8096` and reject other subdomains.
- Add agenix as a flake input and store the Route53 IAM credential as an encrypted secret decryptable by both proxy guests' SSH host keys, exposed to Caddy through its environment file. The repo contains no cleartext credential.
- Amend the `jellyfin-guest` capability so its service address may appear as a named site endpoint while its guest entry and DHCP behavior remain unchanged.
- Document the edge, DNS availability, secrets bootstrap, and external router/Route53 prerequisites.

## Capabilities

### New Capabilities

- `edge-proxy`: the `app.d35c.net` edge across hp1 and hp2, covering the shared site edge definition, dual-node unbound resolution, HA proxy guests with VRRP VIP failover, wildcard TLS via Route53 DNS-01, agenix secret delivery, and forwarding to the Jellyfin upstream.

### Modified Capabilities

- `jellyfin-guest`: its service address is now a named upstream endpoint in the site edge configuration, while its guest entry remains MAC/tap only and the direct DHCP access behavior is preserved.

## Impact

- `flake.nix` and `flake.lock`: add the agenix input; custom Caddy package with the Route53 plugin.
- `sites/home.nix`: structured `site.app` definition.
- `hosts/hp1/default.nix` and `hosts/hp2/default.nix`: shared app local zone; enable unbound on hp2.
- New `guests/proxy/default.nix` plus hp1 and hp2 guest entries.
- New `secrets/` directory with agenix rules and an encrypted Route53 credential file.
- New feature documentation and updates to the Jellyfin, DNS, guest, and README pages.
- External prerequisites: router DHCP reservations for `.18`, `.19`, and `.23`; Route53 hosted zone and restricted IAM user; manual client use of both unbound resolvers.
