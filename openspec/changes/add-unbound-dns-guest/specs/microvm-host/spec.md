# Spec Delta

## MODIFIED Requirements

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
