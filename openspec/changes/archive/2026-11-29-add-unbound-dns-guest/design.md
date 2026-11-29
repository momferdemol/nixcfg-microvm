# Design

## Context

See `proposal.md` for motivation and the delta specs for required behavior. The current guest is `guests/test.nix`, declared as `microvm.vms.test` in `hosts/hp600/microvm.nix`, exposed as `.#test-runner`, and attached to `br0` through a tap named `vm-test`. The host resolves through `192.168.10.1` and nothing depends on the guest.

The reference resolver is a working unbound VM on Proxmox at `192.168.10.10`. It forwards the root zone to `1.1.1.1` and `9.9.9.9`, validates DNSSEC with a root trust anchor, allows `192.168.0.0/16`, and redirects `app.d35c.net` to `192.168.10.23`. This change ports that behavior into the guest at `192.168.10.12` without changing which resolver the LAN uses.

## Goals / Non-Goals

**Goals:**

- One guest with one role, named `unbound`, carrying the same resolver behavior as the Proxmox VM.
- Keep every mutation inside the flake and the guest's persistent `/var`.
- Keep the guest independent of the host's DNS and of the Proxmox VM.

**Non-Goals:**

- Pointing the router, the host, or LAN clients at the guest.
- Retiring or reconfiguring the Proxmox unbound VM.
- Moving the guest from `192.168.10.12` to the old resolver's `.10`.
- Blocklists, a web UI, DoT/DoH upstreams, or recursion instead of forwarding.
- Changing guest CPU, memory, `/var`, SSH policy, or serial console.

## Decisions

### Rename every guest identifier to `unbound`

| Old | New |
|---|---|
| `guests/test.nix` | `guests/unbound.nix` |
| `microvm.vms.test` | `microvm.vms.unbound` |
| `microvm-tap-interfaces@test` | `microvm-tap-interfaces@unbound` |
| `microvm@test` | `microvm@unbound` |
| tap `vm-test` | tap `vm-unbound` |
| hostname `test` | hostname `unbound` |
| `.#test-runner` | `.#unbound-runner` |

Keep the MAC `02:00:00:00:00:01` and the address `192.168.10.12/24`. Rationale: a resolver named `test` is misleading, and renaming now avoids a second rename during cutover. Keeping the MAC and address means the bridge and router see no change. Alternative considered: keep `test` and rename later - rejected because it leaves the specs and README describing the wrong role.

### Unbound via the NixOS module, not a hand-written config

Use `services.unbound` with `settings` for the behavior that is not module-managed. The module creates the `unbound` user and group, the `/var/lib/unbound` state directory, the systemd sandbox, and the root trust anchor service. Do not set `auto-trust-anchor-file`, `directory`, `username`, `chroot`, `pidfile`, or `do-daemonize`; those are module-owned.

Port the reference settings:

- `settings.server.interface = [ "127.0.0.1" "192.168.10.12" ]`
- `settings.server.access-control = [ "127.0.0.0/8 allow" "192.168.10.0/24 allow" ]`
- `settings.server.qname-minimisation = true`
- `settings.server.verbosity = 1`
- `settings.server.private-domain = "app.d35c.net"`
- `settings.server.local-zone` and `local-data` for the `app.d35c.net.` redirect to `192.168.10.23`
- `settings.forward-zone = [{ name = "."; forward-addr = [ "1.1.1.1" "9.9.9.9" ]; }]`
- `enableRootTrustAnchor = true`

Rationale: parity with the resolver that already works, while letting NixOS own lifecycle and hardening. Alternative considered: a raw config file - rejected because it would duplicate the module's user, state directory, and sandbox setup for no gain.

### Bind explicit addresses instead of `0.0.0.0`

The reference VM binds `0.0.0.0` under NetworkManager. The guest uses `systemd-networkd`, which brings in `systemd-resolved` on `127.0.0.53:53`. Binding all addresses can collide with that stub. Bind `127.0.0.1` and `192.168.10.12` explicitly.

Alternative considered: disable `systemd-resolved` and point `/etc/resolv.conf` at unbound - more invasive and unnecessary when explicit binds avoid the conflict.

### Keep localhost in the access-control list

The module's default access-control list includes localhost, but setting `access-control` replaces it. Because `services.unbound.resolveLocalQueries` defaults to true and the guest resolves through itself, omitting `127.0.0.0/8` would make the guest's own lookups REFUSED. List localhost and the LAN explicitly.

### Leave the guest's own resolution on the module default

Keep `resolveLocalQueries = true`, which prepends `127.0.0.1` to the guest's nameservers. The guest then dogfoods the resolver it serves. The existing `networking.nameservers = [ "192.168.10.1" ]` can remain as an additional entry; verify with `resolvectl status` and `dig` whether the guest actually uses the local instance.

Alternative considered: set `resolveLocalQueries = false` so the guest's system resolver stays on the router - rejected because it hides resolver failures from the guest itself.

### Open DNS on the guest firewall only

Add `53/tcp` and `53/udp` to `networking.firewall.allowedTCPPorts` / `allowedUDPPorts` alongside `22/tcp`. The guest is only on `br0`, and unbound's access-control is the real policy boundary. The host firewall needs no change because bridged traffic does not pass through the host's IP stack.

### No cutover in this change

Leave the host's `dns = [ "192.168.10.1" ]` and the router DHCP configuration alone. The guest answers at `.12` for direct testing, but nothing uses it by default. This keeps the host buildable if the guest is down and makes the resolver independently verifiable before it becomes critical.

The later cutover change decides whether to keep `.12` and repoint clients or move the guest to `.10` after stopping the Proxmox VM. That decision does not affect this design.

## Risks / Trade-offs

- **systemd-resolved and unbound contend for port 53** -> bind `127.0.0.1` and `.12` explicitly; verify with `ss -lntup` and a guest-local `dig`.
- **Access-control omits localhost** -> include `127.0.0.0/8`; verify `dig @127.0.0.1` inside the guest.
- **DNSSEC fails because the guest clock is wrong** -> the guest uses NTP and UTC; verify a valid signed name resolves and a broken one returns SERVFAIL.
- **Root key is the only persistent resolver state** -> it lives on `/var`; wiping `/var` only forces re-bootstrapping.
- **The rename breaks old references** -> update `flake.nix`, `hosts/hp600/microvm.nix`, README, and specs in the same change; rollback by restoring the previous generation, which reintroduces `microvm@test`.
- **Forwarding is untestable on a dev machine without an uplink** -> document that `dig @192.168.10.12` needs `br0` to have an uplink; local-zone answers still work without one.
- **The guest is now a LAN-reachable resolver before cutover** -> access-control limits answers to the LAN, and no client is configured to use it yet.

## Migration Plan

1. Rename the guest file and identifiers, add the unbound service and firewall rules, and build/evaluate the host and runner.
2. Restart `microvm@unbound` (or switch the host) and verify `eth0` is `192.168.10.12/24`, SSH still works, and port 53 is listening.
3. From the host, verify `dig @192.168.10.12` for a public name, a DNSSEC-broken name, and `app.d35c.net`.
4. Leave the router and host resolver on `192.168.10.1`; note the staging boundary in the README.
5. Roll back by returning to the previous host generation, which restores `microvm@test` and the pre-change guest.
