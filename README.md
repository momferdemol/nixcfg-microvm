
<pre>
  Title: Multi-node with microVMs
  Author: Momfer de Mol
  Status: Active
  Created: 20-12-2026
</pre>

# Multi-node NixOS site with declarative microVMs

This repository describes a small NixOS site: physical hosts that share one
LAN, plus declarative microVM guests that run on those hosts. A single flake
defines the site plan, every host configuration, the guest inventory, and the
shared modules and roles.

## Features

- [Multi-node site definition](docs/feature/multi-node-site.md) — one plan for
  LAN facts, host addresses, shares, and the guest inventory.
- [Declarative microVM guests](docs/feature/microvm-guests.md) — host-agnostic
  guest definitions with per-node runner packages.
- [Site validation](docs/feature/site-validation.md) — fail-fast checks for
  guest MACs, taps, and hostnames.
- [Host baseline](docs/feature/host-baseline.md) — common boot, kernel,
  account, SSH, and package policy for every node.
- [Bridged host networking](docs/feature/bridged-host-network.md) — a
  systemd-networkd bridge shared by the host and guest taps.
- [Node-local DNS resolver](docs/feature/dns-resolver.md) — a configurable
  unbound role with DNSSEC and local zones.
- [On-demand NFS fileshare mounts](docs/feature/nfs-fileshare.md) — read-only
  automounted exports with one shared policy.
- [Guest baseline](docs/feature/guest-baseline.md) — the host-agnostic guest
  envelope.
- [Edge proxy](docs/feature/edge-proxy.md) — a two-node HA reverse proxy and
  DNS entry point for `app.d35c.net` with wildcard TLS and a floating VIP.
- [Key-only administrative access](docs/feature/administrative-access.md) — one
  public key list for hosts and guests.
- [Harmonia binary cache](docs/feature/harmonia-cache.md) — a private HTTPS
  cache on `tuf` serving the host store with a signed agenix-managed key.

## Flake outputs

- `.#<node>` — the NixOS configuration for each host declared in the site plan.
- `.#<node>-<guest>-runner` — a runner package for each declared guest. A node
  with an empty guest inventory produces no runner.

## Layout

```
flake.nix                 # inputs, host definitions, generated guest runners
flake.lock                # pinned nixpkgs and microvm.nix
nix/
  sites/home.nix          # site plan: LAN facts, host entries, guest inventory
  lib/keys.nix            # administrative public keys
  hosts/<node>/           # hardware and node-specific configuration
  modules/host/           # common host modules
  modules/guest/          # host-agnostic guest modules
  guests/<guest>/         # guest definitions, one directory per guest
  roles/                  # reusable host or guest roles
  secrets/                # agenix rules and encrypted secrets
docs/feature/             # one page per capability
docs/explainer/           # background, design rationale, and host install guide
openspec/                 # spec-driven change records
```

## Documentation

- `docs/feature/` describes what the repository can do, with one file per feature.
- `docs/explainer/` covers the background and design rationale behind those features.
- `docs/guest/` describes the guests you can run on one of more hosts. 
