# Spec Delta

## ADDED Requirements

### Requirement: Site node inventory
The flake SHALL expose a NixOS configuration for every node in the site plan, and each node SHALL use its site-assigned address, uplink, bridge, and guest inventory.

#### Scenario: hp600 configuration evaluates
- **WHEN** `nixosConfigurations.hp600` is evaluated
- **THEN** its hostname is `hp600`, its site address is `192.168.10.11/24`, and its guests are the entries under `hp600` in the site plan

#### Scenario: hp601 configuration evaluates
- **WHEN** `nixosConfigurations.hp601` is evaluated with its hardware file present
- **THEN** its hostname is `hp601`, its site address is `192.168.10.13/24`, and its guests are the entries under `hp601` in the site plan

## MODIFIED Requirements

### Requirement: Stable LAN addressing
Each site node SHALL present a bridge `br0` that enslaves its site uplink, SHALL be reachable at its site-assigned address on `br0` after every boot, and SHALL use `192.168.10.1` as its default gateway and DNS resolver.

#### Scenario: Host reachable after reboot
- **WHEN** hp600 completes booting
- **THEN** `br0` carries `192.168.10.11/24`, the node can reach `192.168.10.1`, and the node answers on `192.168.10.11`

#### Scenario: hp601 reachable after reboot
- **WHEN** hp601 completes booting
- **THEN** `br0` carries `192.168.10.13/24`, the node can reach `192.168.10.1`, and the node answers on `192.168.10.13`

#### Scenario: Wired interface is a bridge port
- **WHEN** a node has finished configuring its network
- **THEN** its site uplink is up, has `br0` as its master, and holds no IPv4 address of its own

#### Scenario: Outbound name resolution
- **WHEN** a command on a node resolves a public hostname
- **THEN** resolution succeeds through `192.168.10.1`

### Requirement: KVM-backed guest runtime
The host SHALL load KVM support and SHALL grant the microvm runtime user access to `/dev/kvm` so a declared guest can start without root intervention.

#### Scenario: Guest starts under KVM
- **WHEN** the microvm service for a declared guest starts
- **THEN** qemu runs with KVM acceleration and the guest reaches a login prompt

### Requirement: Supervised guest autostart
The host SHALL run each declared guest as a systemd service that starts after boot and restarts if the guest process exits unexpectedly.

#### Scenario: Guest starts with the host
- **WHEN** a node finishes booting with a guest declared
- **THEN** the `microvm@<guest>` service is active without manual intervention

#### Scenario: Guest restarts after failure
- **WHEN** a declared guest's process is killed
- **THEN** systemd restarts it and the guest becomes reachable again

### Requirement: Guest tap on the LAN bridge
The host SHALL create the tap declared by each guest, grant it to the microvm runtime user, attach it to `br0`, and bring it up before the guest starts, so the guest is a port on the LAN bridge.

#### Scenario: Tap attached before the guest starts
- **WHEN** `microvm-tap-interfaces@<guest>` completes
- **THEN** the guest's tap exists, is up, is owned by the microvm user, and has `br0` as its master

#### Scenario: Guest starts as a bridge port
- **WHEN** `microvm@<guest>` starts after boot
- **THEN** qemu uses the guest's tap interface and the guest is reachable as a peer on `192.168.10.0/24`

#### Scenario: Tap is cleaned up with the guest
- **WHEN** a guest service is stopped
- **THEN** its tap interface is removed while `br0` and the host address remain in place
