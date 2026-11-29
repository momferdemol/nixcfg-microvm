# Design

## Context

See `proposal.md` for motivation and the delta specs for required behavior.

Phase 1 configuration:

- `hosts/hp600/microvm.nix` sets `networking.useNetworkd = true` and gives
  `eno1` static `192.168.10.11/24`, gateway and DNS `192.168.10.1`.
- `guests/test.nix` declares one qemu `type = "user"` interface, DHCP, and
  `microvm.forwardPorts` for `127.0.0.1:2222 -> 22`.
- microvm.nix is pinned at `430a46d03ef15f1b8b715fafa85f21847960b783`.

Relevant microvm.nix behavior at that revision:

- For each `microvm.interfaces` entry with `type = "tap"`, the guest's
  generated runner includes a `tap-up` script that creates the tap named by
  `id`, sets it up, and `tap-down` that deletes it.
- The host module starts `microvm-tap-interfaces@test` before
  `microvm@test`; that service executes the runner's `tap-up`.
- `microvm.binScripts.tap-up` can be extended with `lib.mkAfter`, so the
  guest definition owns the bridge attach step.
- `microvm.forwardPorts` asserts that at least one interface is
  `type = "user"`, so the `2222` forward cannot remain with a tap-only guest.
- The guest uses systemd-networkd by default (`microvm.optimize.enable`),
  and Phase 1 observed the qemu NIC as `eth0`.

## Goals / Non-Goals

**Goals:**

- Make the host the L2 path between `eno1` and the guest, with the host's
  existing LAN address preserved on a bridge.
- Keep one guest definition used by both hp600 and `.#test-runner`, so the
  LAN guest can be exercised before the host switch.
- Keep the change reversible through ordinary NixOS generations.

**Non-Goals:**

- Providing a loopback `2222` fallback, NAT, or a proxy for guest SSH.
- Supporting macvtap, qemu `type = "bridge"`, or DHCP on the guest.
- Changing guest CPU, memory, storage, SSH policy, or serial console.
- Automating router DHCP reservations or remote deployment.

## Decisions

### Tap interface on a systemd-networkd bridge `br0`

Create `br0` as a systemd-networkd netdev, enslave `eno1` to it, and move the
host's `192.168.10.11/24`, gateway, and DNS configuration from `eno1` to
`br0`. The guest uses `type = "tap"`, `id = "vm-test"`, and the existing MAC
`02:00:00:00:00:01`; `microvm.binScripts.tap-up` appends an `ip link set dev
vm-test master br0` step.

Rationale:

- A bridge with a tap is a true LAN segment: the host, the guest, and other
  LAN machines can all reach each other at L2. macvtap would leave the host
  unable to reach its own guest over that interface.
- `type = "tap"` keeps interface creation explicit and visible in
  `tap-up`; qemu does not need `qemu-bridge-helper`, and qemu keeps its
  sandbox.
- The host already uses `systemd-networkd`, so the bridge is expressed in the
  same configuration model rather than mixing scripted networking in.

Alternatives considered:

- **macvtap on `eno1`** — fewer host changes, but breaks host-to-guest
  traffic, which would undermine direct SSH from the host.
- **qemu `type = "bridge"`** — works with an existing `br0`, but adds the
  bridge-helper wrapper, `bridge.conf`, and a qemu sandbox exception for no
  behavioral gain over a managed tap.
- **A bridge with no uplink** — would isolate the guest from the rest of the
  LAN, contrary to the requirement.

### Bridge readiness before tap creation

Add `wants = [ "network-online.target" ]` and
`after = [ "network-online.target" ]` to
`systemd.services."microvm-tap-interfaces@test"`.

Rationale: `microvm-tap-interfaces@` otherwise only orders after
`network.target`, which does not guarantee that systemd-networkd has created
and configured `br0`. Attaching a tap to a missing bridge fails. Waiting for
`network-online.target` makes the host's static bridge configuration a
precondition for guest start. A device-unit dependency on
`sys-subsystem-net-devices-br0.device` was considered, but it waits only for
appearance, not address configuration, and can stall boot for the device
timeout if the bridge fails to appear.

### Static guest configuration through standard NixOS networking options

Disable DHCP and configure `eth0` with `192.168.10.12/24`, default gateway
`192.168.10.1`, and nameserver `192.168.10.1` using `networking.interfaces`,
`networking.defaultGateway`, and `networking.nameservers`.

Rationale: the guest already runs systemd-networkd, Phase 1 confirms `eth0`
is the interface name, and these options keep the guest readable. Matching
the interface by MAC with a hand-written `.network` file was considered, but
adds duplication without a demonstrated naming problem.

Remove the `type = "user"` interface and `forwardPorts` entirely. Direct SSH
to `192.168.10.12:22` replaces the loopback forward. Keep the existing
key-only root SSH policy and the guest firewall's TCP 22 allowance.

### One guest definition, with an explicit local bridge prerequisite

Keep `.#test-runner` pointed at the same guest configuration. Because the
runner now contains a tap `tap-up`, the README documents that a development
machine must provide a `br0` bridge and run `tap-up` before `microvm-run`.
For host-only smoke testing, a bridge with `192.168.10.11/24` on the dev
machine is enough to reach the guest at `192.168.10.12`; outbound LAN access
requires attaching an uplink and is not required to validate boot or SSH.

Alternative considered: parameterize the guest to use user networking for
`test-runner`. Rejected because it would test a different network path from
production and risk drift between the two variants.

## Risks / Trade-offs

- **Host becomes unreachable during the switch** → perform the switch with
  console access, build the configuration before switching, keep the previous
  generation, and verify `br0`, `eno1`, addresses, and routes immediately
  after reboot.
- **`br0` is not ready when `tap-up` runs** → order the tap service after
  `network-online.target` and verify the unit ordering on the host.
- **Address collision on `192.168.10.12`** → reserve `.12` outside the
  router's DHCP pool before switching, and verify no other device answers at
  that address.
- **Bridge or tap misconfiguration leaves the guest without network** → the
  serial console and `journalctl -u microvm-tap-interfaces@test -u
  microvm@test` remain available; roll back the generation if needed.
- **Local runner needs elevated setup** → document the dev-machine `br0`
  creation and `tap-up` step; runner smoke testing stays optional.
- **Guest is now directly exposed to the LAN on port 22** → keep key-only
  root authentication and the minimal TCP 22 firewall rule; no password
  authentication is introduced.

## Migration Plan

1. Build and evaluate the new host and runner before touching the host.
2. Copy the repository to `/etc/nixos` and switch with a monitor/keyboard or
   serial console attached, because `eno1` loses its address.
3. After reboot, verify `br0` has `192.168.10.11/24`, `eno1` is a bridge
   port, `vm-test` is attached to `br0`, and the guest answers at
   `192.168.10.12`.
4. Update clients and documentation to use `ssh root@192.168.10.12`; stop
   using `127.0.0.1:2222`.
5. Roll back with `nixos-rebuild switch --rollback` or the systemd-boot menu
   if host access or guest networking fails. The previous generation restores
   the `eno1` address and user-mode guest networking.
