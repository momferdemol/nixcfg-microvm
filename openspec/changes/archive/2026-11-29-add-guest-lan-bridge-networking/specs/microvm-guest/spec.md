# Spec Delta

## ADDED Requirements

### Requirement: LAN network membership
The guest SHALL configure `eth0` with static `192.168.10.12/24`, use `192.168.10.1` as default gateway and DNS resolver, keep DHCP disabled, and have outbound TCP connectivity through the LAN.

#### Scenario: Guest receives its static address
- **WHEN** the guest finishes booting
- **THEN** `eth0` has `192.168.10.12/24` and the default route points at `192.168.10.1`

#### Scenario: Guest reaches the internet
- **WHEN** a root shell in the guest opens a TCP connection to a public endpoint
- **THEN** the connection succeeds through the LAN gateway

#### Scenario: Address does not depend on DHCP
- **WHEN** the guest has been up longer than a DHCP lease would take
- **THEN** `eth0` still carries `192.168.10.12/24`

### Requirement: Direct LAN SSH
The guest SHALL run sshd, SHALL accept only public-key authentication for root, and SHALL be reachable at `192.168.10.12:22` from the host and other machines on `192.168.10.0/24`.

#### Scenario: Key-based login over the LAN
- **WHEN** an operator runs `ssh root@192.168.10.12` from the host or another LAN machine with the authorized key
- **THEN** the guest grants a root shell

#### Scenario: Password authentication is refused
- **WHEN** a client attempts SSH password authentication against `192.168.10.12:22`
- **THEN** the guest refuses the method

## MODIFIED Requirements

### Requirement: Portable guest runner
The flake SHALL expose the guest runner as a buildable package so the same guest configuration can be booted on another x86_64 Linux machine with KVM, without the hp600 host, when that machine provides a bridge named `br0` and the runner's `tap-up` script is run before `microvm-run`.

#### Scenario: Build and boot off-host
- **WHEN** `nix build .#test-runner` is run on another Linux machine, a `br0` bridge exists, `tap-up` is run, and the resulting runner is started
- **THEN** the guest boots with the same configuration and LAN address used on hp600

## REMOVED Requirements

### Requirement: User-mode networking
**Reason**: The guest must be a LAN peer on `192.168.10.0/24`, not an isolated slirp client on `10.0.2.15/24`.
**Migration**: Configure the tap interface with static `192.168.10.12/24` and gateway/DNS `192.168.10.1`; remove the user-mode interface and slirp DHCP.

### Requirement: SSH through the host
**Reason**: The `127.0.0.1:2222` port forward is incompatible with tap networking and is no longer needed once the guest has a LAN address.
**Migration**: Connect directly to `ssh root@192.168.10.12`; key-only root authentication is unchanged and the host-loopback forward is removed.
