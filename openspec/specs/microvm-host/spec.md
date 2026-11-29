# microvm-host Specification

## Purpose

Each site node is a declaratively managed NixOS host that provides stable LAN addressing, administrative SSH access, and a supervised microvm runtime for site-declared guests.

## Requirements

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

### Requirement: Administrative SSH access
The host SHALL run an SSH server and SHALL allow the administrative user to authenticate with an authorized public key.

#### Scenario: Admin logs in with a key
- **WHEN** the administrative user connects to the host's SSH port with their private key
- **THEN** the login succeeds and the user has sudo access

### Requirement: KVM-backed guest runtime
The host SHALL load KVM support and SHALL grant the microvm runtime user access to `/dev/kvm` so a declared guest can start without root intervention.

#### Scenario: Guest starts under KVM
- **WHEN** the microvm service for the unbound guest starts
- **THEN** qemu runs with KVM acceleration and the guest reaches a login prompt

### Requirement: Supervised guest autostart
The host SHALL run the declared unbound guest as a systemd service that starts after boot and restarts if the guest process exits unexpectedly.

#### Scenario: Guest starts with the host
- **WHEN** the host finishes booting
- **THEN** the `microvm@unbound` service is active without manual intervention

#### Scenario: Guest restarts after failure
- **WHEN** the guest process is killed
- **THEN** systemd restarts it and the guest becomes reachable again

### Requirement: Installed system remains bootable
A host rebuild SHALL preserve the existing systemd-boot configuration, root and boot filesystems, swap device, administrative user, locale, and timezone.

#### Scenario: Rebuild and reboot
- **WHEN** the host is rebuilt and rebooted
- **THEN** the machine boots the new generation and the existing user, filesystems, and swap are intact

#### Scenario: Roll back a bad generation
- **WHEN** the new generation fails to provide working host access
- **THEN** the previous generation remains selectable from the boot menu

### Requirement: Guest tap on the LAN bridge
The host SHALL create a tap interface named `vm-unbound`, grant it to the microvm runtime user, attach it to `br0`, and bring it up before the unbound guest starts, so the guest is a port on the LAN bridge.

#### Scenario: Tap attached before the guest starts
- **WHEN** `microvm-tap-interfaces@unbound` completes
- **THEN** `vm-unbound` exists, is up, is owned by the microvm user, and has `br0` as its master

#### Scenario: Guest starts as a bridge port
- **WHEN** `microvm@unbound` starts after boot
- **THEN** qemu uses the `vm-unbound` tap interface and the guest is reachable as a peer on `192.168.10.0/24`

#### Scenario: Tap is cleaned up with the guest
- **WHEN** the unbound guest service is stopped
- **THEN** the `vm-unbound` interface is removed while `br0` and the host address remain in place
