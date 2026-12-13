# Node-local DNS resolver

## What it provides

`roles/dns.nix` wraps unbound as a reusable, host-agnostic role. It exposes:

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

## Scope

The role does not change router DHCP settings or client resolver configuration.
The cutover from the gateway resolver is a separate concern.
