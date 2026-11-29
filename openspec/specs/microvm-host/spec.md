# microvm-host Specification

## Purpose

The hp600 machine is a declaratively managed NixOS host that provides stable LAN addressing, administrative SSH access, and a supervised microvm runtime.

## Requirements

### Requirement: Stable LAN addressing
The host SHALL be reachable at `192.168.10.11/24` on its wired interface after every boot, SHALL use `192.168.10.1` as its default gateway, and SHALL resolve DNS through the configured resolver.

#### Scenario: Host reachable after reboot
- **WHEN** the host completes booting
- **THEN** it answers on `192.168.10.11` and can reach `192.168.10.1`

#### Scenario: Outbound name resolution
- **WHEN** a command on the host resolves a public hostname
- **THEN** resolution succeeds through the configured DNS server

### Requirement: Administrative SSH access
The host SHALL run an SSH server and SHALL allow the administrative user to authenticate with an authorized public key.

#### Scenario: Admin logs in with a key
- **WHEN** the administrative user connects to the host's SSH port with their private key
- **THEN** the login succeeds and the user has sudo access

### Requirement: KVM-backed guest runtime
The host SHALL load KVM support and SHALL grant the microvm runtime user access to `/dev/kvm` so a declared guest can start without root intervention.

#### Scenario: Guest starts under KVM
- **WHEN** the microvm service for the test guest starts
- **THEN** qemu runs with KVM acceleration and the guest reaches a login prompt

### Requirement: Supervised guest autostart
The host SHALL run the declared test guest as a systemd service that starts after boot and restarts if the guest process exits unexpectedly.

#### Scenario: Guest starts with the host
- **WHEN** the host finishes booting
- **THEN** the `microvm@test` service is active without manual intervention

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
