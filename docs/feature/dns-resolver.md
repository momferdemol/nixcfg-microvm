# Node-local DNS resolver

## What it provides

`nix/roles/dns.nix` wraps unbound as a reusable, host-agnostic role. It exposes:

- `enable` — turn the resolver on for a host.
- `interfaces` — addresses the resolver listens on.
- `allowedClients` — client networks permitted to query it.
- `forwarders` — upstream resolvers for the root forward zone.
- `privateDomains` — domains treated as private.
- `localZones` and `localData` — local zone declarations and records in unbound
  syntax.
- `useAsSystemResolver` — whether unbound becomes the host resolver.

The role enables DNSSEC validation with a root trust anchor, qname
minimisation, and forwarding of the root zone to the configured upstreams. It
opens port 53 over TCP and UDP and starts after `network-online.target` so it
can bind a bridge address.

## Behaviour

Local zones answer site names regardless of uplink state; forwarded public
names need a working uplink. `useAsSystemResolver` stays false, which prevents
the nixpkgs unbound module from prepending or reordering the host resolver
list. Host resolver lists are configured explicitly from the site plan instead.

## Explicit host resolvers

`site.resolvers` in `nix/sites/home.nix` declares the resolver addresses
`192.168.10.11` (hp1) and `192.168.10.12` (hp2) in preference order.
`nix/modules/host/network.nix` derives both `networking.nameservers` and the
`br0` systemd-networkd DNS list from that single value:

- hp1 uses `127.0.0.1` first and falls back to hp2 at `192.168.10.12`;
- hp2 uses `127.0.0.1` first and falls back to hp1 at `192.168.10.11`;
- tuf uses `192.168.10.11` followed by `192.168.10.12` and runs no DNS role.

Guests keep using the site gateway as their nameserver (or the DHCP lease's
DNS servers for DHCP guests); host resolver changes do not affect them.

The role is enabled per host, not as a site-wide singleton. Enabling it on
several nodes makes each answer independently, so any local zones must agree if
more than one node serves them.

## Dual-host app and dev zones

`nix/modules/host/app-dns.nix` is imported by both hp1 and hp2. It imports the DNS
role and derives the `app.d35c.net` and `dev.d35c.net` configuration from
`site.app`, `site.dev`, and the node's own `site.hosts.<node>.address`:

- unbound listens on `127.0.0.1` and that node's site address only;
- clients from `127.0.0.0/8` and `site.lan` are allowed;
- `app.d35c.net` is a private domain with a `redirect` local zone whose A
  record is the edge VIP `192.168.10.16`;
- `dev.d35c.net` is a private domain with a `static` local zone and explicit
  per-service A records derived from `site.dev.services`, currently
  `forgejo.dev.d35c.net A 192.168.10.25` and
  `harmonia.dev.d35c.net A 192.168.10.26`;
- `useAsSystemResolver` remains false.

The `redirect` zone answers both `app.d35c.net` and every subdomain such as
`jellyfin.app.d35c.net` with the VIP. The `static` dev zone does not wildcard:
declared dev names resolve directly to their fixed guest addresses, while
undeclared names under `dev.d35c.net` are answered locally as absent rather
than being handed a shared address. Adding another dev guest adds an explicit
record from `site.dev.services`, a guest entry, and per-guest ingress; the
proxy guests and their `*.app.d35c.net` certificates stay unchanged. Because
both nodes compute the zones from the same site entries, their answers cannot
drift while the resolver addresses stay node-specific. Either host can answer
app and dev queries without the other.

`tuf` hosts no DNS role and does not import `app-dns.nix`; dev resolution is
served only by hp1 and hp2, and `tuf` resolves dev names through the explicit
`192.168.10.11` / `192.168.10.12` resolver list. The site plan keeps the
retired placeholder `192.168.10.17` unused; the Forgejo guest and its dev
record use `192.168.10.25`, and the Harmonia guest and its dev record use
`192.168.10.26`.

## Scope and LAN prerequisite

The role does not change router DHCP settings or client resolver configuration.
Hosts use the explicit site resolver list, but LAN clients must still use hp1
or hp2 as their resolver (or query it directly) to see `dev.d35c.net` names;
clients still using the router resolver do not receive them until the separate
cutover happens. `tuf` does not provide a resolver.
