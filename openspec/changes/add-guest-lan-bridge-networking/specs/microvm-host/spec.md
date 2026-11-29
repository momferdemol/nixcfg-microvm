# Spec Delta

## MODIFIED Requirements

### Requirement: Stable LAN addressing
The host SHALL present a bridge `br0` that enslaves `eno1`, SHALL be reachable at `192.168.10.11/24` on `br0` after every boot, and SHALL use `192.168.10.1` as its default gateway and DNS resolver.

#### Scenario: Host reachable after reboot
- **WHEN** the host completes booting
- **THEN** `br0` carries `192.168.10.11/24`, the host can reach `192.168.10.1`, and the host answers on `192.168.10.11`

#### Scenario: Wired interface is a bridge port
- **WHEN** the host has finished configuring its network
- **THEN** `eno1` is up, has `br0` as its master, and holds no IPv4 address of its own

#### Scenario: Outbound name resolution
- **WHEN** a command on the host resolves a public hostname
- **THEN** resolution succeeds through `192.168.10.1`

## ADDED Requirements

### Requirement: Guest tap on the LAN bridge
The host SHALL create a tap interface named `vm-test`, grant it to the microvm runtime user, attach it to `br0`, and bring it up before the test guest starts, so the guest is a port on the LAN bridge.

#### Scenario: Tap attached before the guest starts
- **WHEN** `microvm-tap-interfaces@test` completes
- **THEN** `vm-test` exists, is up, is owned by the microvm user, and has `br0` as its master

#### Scenario: Guest starts as a bridge port
- **WHEN** `microvm@test` starts after boot
- **THEN** qemu uses the `vm-test` tap interface and the guest is reachable as a peer on `192.168.10.0/24`

#### Scenario: Tap is cleaned up with the guest
- **WHEN** the test guest service is stopped
- **THEN** the `vm-test` interface is removed while `br0` and the host address remain in place
