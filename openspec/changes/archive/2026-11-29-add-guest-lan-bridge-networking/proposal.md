# Proposal

## Why

Phase 1 put the test guest behind qemu user-mode networking, so it is only
reachable through the host loopback forward `127.0.0.1:2222` and is not a
member of the LAN. Phase 2 should give the guest a first-class address on
`192.168.10.0/24` so it behaves like any other machine on the network and can
be reached directly, without a per-port forward or an SSH jump host.

Doing it now validates the bridge/tap path on the one disposable guest before
more guests depend on it, while the host is still easy to recover from console.

## What Changes

- **Host LAN bridge**: introduce a systemd-networkd bridge `br0`, enslave
  `eno1` to it, and move the host's static `192.168.10.11/24`, gateway
  `192.168.10.1`, and DNS settings from `eno1` onto `br0`. **BREAKING** for
  the host's network stack during the switch: the host address disappears
  from `eno1` and appears on `br0`, so the rebuild needs console access.
- **Guest tap interface**: replace the guest's qemu user-mode interface with
  a microvm `type = "tap"` interface named `vm-test` using MAC
  `02:00:00:00:00:01`, and attach that tap to `br0` from the generated
  `tap-up` script.
- **Guest static LAN addressing**: configure the guest with static
  `192.168.10.12/24` on `eth0`, default gateway and DNS `192.168.10.1`, and
  DHCP disabled.
- **Remove the host port forward**: drop `microvm.forwardPorts` and the
  `127.0.0.1:2222` mapping. The guest is reached directly at
  `192.168.10.12:22`; password authentication and key-only root login stay
  unchanged.
- **Documentation and smoke-test prerequisites**: update the README so host
  and guest verification use LAN addresses, describe the bridge topology and
  the console/rollback risk, and state that the portable `test-runner` now
  needs a `br0` bridge on the machine that boots it.

Out of scope:

- macvtap, qemu `type = "bridge"` interfaces, or keeping a loopback `2222`
  proxy/NAT alongside the LAN path;
- guest DHCP, IPv6, multiple addresses, or a second guest interface;
- changing the guest firewall beyond the existing SSH allowance;
- sharing the host `/nix/store` with the guest, writable store overlays,
  additional guests, or remote deployment;
- changing the guest's CPU, memory, `/var` volume, SSH identity, or serial
  console behavior.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `microvm-host`: the host's LAN address moves onto a bridge, and the host
  must create and supervise a tap interface attached to that bridge so the
  guest is a LAN peer.
- `microvm-guest`: the guest's user-mode/DHCP networking and host-forwarded
  SSH are replaced by a tap interface with static LAN addressing and direct
  SSH access; the portable runner now depends on a host bridge.

## Impact

- **Host networking:** `eno1` becomes a bridge port and the host's static
  address moves to `br0`. A mistake can make the host unreachable over SSH;
  the previous generation remains bootable and the README must call for
  console access during the switch.
- **Guest networking:** the guest loses slirp DHCP and the `2222` forward.
  It gains a LAN address, router-provided outbound connectivity, and direct
  reachability from the host and other LAN machines. The router must not
  hand out `192.168.10.12` to another device.
- **Host services:** microvm.nix's tap setup service gains a dependency on a
  ready `br0`; its generated `tap-up` script attaches the tap to the bridge.
- **Guest services:** sshd and its key-only root policy are unchanged; only
  the address clients use changes.
- **Local testing:** `.#test-runner` still builds the same guest, but a
  development machine must provide a `br0` bridge and run the runner's
  `tap-up` step before the guest has networking.
- **Secrets:** none added; the repository continues to hold only public keys.
