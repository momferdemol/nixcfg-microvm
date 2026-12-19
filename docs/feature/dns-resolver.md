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
names need a working uplink. `useAsSystemResolver` defaults to false, which
prevents the nixpkgs unbound module from prepending `127.0.0.1` to the host
resolver list. A host can therefore run the resolver and be tested directly
while clients still use the existing gateway resolver.

The role is enabled per host, not as a site-wide singleton. Enabling it on
several nodes makes each answer independently, so any local zones must agree if
more than one node serves them.

## Dual-host app zone

`nix/modules/host/app-dns.nix` is imported by both hp1 and hp2. It imports the DNS
role and derives the `app.d35c.net` configuration from `site.app` and the
node's own `site.hosts.<node>.address`:

- unbound listens on `127.0.0.1` and that node's site address only;
- clients from `127.0.0.0/8` and `site.lan` are allowed;
- `app.d35c.net` is a private domain with a `redirect` local zone whose A
  record is the edge VIP `192.168.10.16`;
- `useAsSystemResolver` remains false.

The `redirect` zone answers both `app.d35c.net` and every subdomain such as
`jellyfin.app.d35c.net` with the VIP. Because both nodes compute the zone from
the same site entry, their answers cannot drift while the resolver addresses
stay node-specific. Either host can answer app queries without the other.

## Scope

The role does not change router DHCP settings or client resolver configuration.
The cutover from the gateway resolver is a separate concern.
