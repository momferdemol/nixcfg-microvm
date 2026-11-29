# Proposal

## Why

The repository currently describes one host (`hp600`) with one bundled guest (`unbound`). A second, similar HP node should be deployable at any time from the same configuration, but the current layout duplicates host policy in a single node directory, hardcodes the DNS service inside a guest, and makes guests depend on the host's bridge name. The DNS service is also node infrastructure, not a disposable guest workload.

## What Changes

- Introduce a shared site plan, `sites/home.nix`, that owns the LAN facts for both nodes: gateway, prefix, bridge, app address, and the per-node host and guest addresses and MACs. Both nodes are on the same LAN, so addresses are unique and hp600 is `.11`, hp601 is `.13`.
- Generalize the host layer into common configuration under `modules/host/` and per-node configuration under `hosts/hp600/` and `hosts/hp601/`. Only the hardware file, node identity, address, uplink, and optional roles differ per node.
- Extract DNS into `roles/dns.nix`, a role module that enables unbound, DNSSEC validation, the LAN ACL, the local `app.d35c.net` redirect, and DNS firewall ports. **BREAKING** DNS moves from the `unbound` guest to the hp600 node at `192.168.10.11`; the old guest `.12` endpoint, its `/var` volume, and its SSH host key are retired. hp601 can enable the same role at `.13` when it deploys.
- Keep all three upstream forwarders: `1.1.1.1`, `9.9.9.9`, and `208.67.222.222`.
- Scaffold a host-agnostic guest framework under `modules/guest/` and `modules/host/`. A guest receives `site`, its own `guest` identity, and a tap name; the host attaches that tap to the site bridge. No guest imports a host file, references `br0`, or knows a node name. The guest inventory starts empty.
- Generate runner packages per node and guest as `<node>-<guest>-runner`. **BREAKING** `.#unbound-runner` is removed; no runner exists until a guest is declared.
- Define both `nixosConfigurations.hp600` and `nixosConfigurations.hp601`, but keep hp600 as the only deployment target. hp601's hardware file is generated on that machine before its first switch.
- Keep the DNS cutover staged: hp600 serves the resolver at `.11`, while the host and LAN clients continue to use `192.168.10.1` until a separate change.

## Capabilities

### New Capabilities

- `dns`: A node-local DNS role providing a forwarding, DNSSEC-validating resolver on the node's LAN address, with a LAN access policy, three upstreams, a local redirect zone, and DNS firewall rules.

### Modified Capabilities

- `microvm-host`: Host requirements generalize from the single hp600 machine to site-assigned nodes on a shared LAN, and guest declarations become per-site/guest instances rather than one hardcoded guest.
- `microvm-guest`: DNS requirements move out of the guest capability. The guest envelope becomes host-agnostic and site-instantiated, and the portable runner output is named per node and guest.

## Impact

- New: `sites/home.nix`, `modules/host/*`, `modules/guest/*`, `roles/dns.nix`, `hosts/hp601/*`, `guests/README.md`.
- Changed: `flake.nix`, `hosts/hp600/default.nix`, `hosts/hp600/microvm.nix` (removed or reduced), `README.md`.
- Removed: `guests/unbound.nix`; the current unbound guest and its `.#unbound-runner` output.
- Specs: new `openspec/specs/dns/spec.md`; modified `microvm-host` and `microvm-guest`.
- Deployment: hp600 is switched now; hp601 is defined but not deployed. The router, DHCP pool, and LAN client configuration are unchanged.
