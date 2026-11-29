# microvm-guest Specification

## Purpose

A minimal NixOS test guest can be declared inline in the host flake, booted under qemu, accessed over SSH, and restarted without losing its persistent state.

## Requirements

### Requirement: Declared guest resources
The test guest SHALL boot with 2 virtual CPUs and 1024 MB of RAM as declared in its configuration.

#### Scenario: Guest reports declared resources
- **WHEN** a root shell in the guest runs `nproc` and `free -m`
- **THEN** it reports 2 CPUs and approximately 1024 MB of memory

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

### Requirement: First-boot serial console
The guest SHALL provide an autologin root shell on its serial console so the first boot can be inspected without network access.

#### Scenario: Serial console reaches a shell
- **WHEN** the guest is started in the foreground and its serial console is attached
- **THEN** a root shell is presented without a password prompt

### Requirement: Persistent guest state
The guest SHALL keep `/var` on a persistent volume across guest restarts and host reboots, while its root filesystem remains disposable.

#### Scenario: /var survives a restart
- **WHEN** a file is created under `/var`, the guest is restarted, and the guest boots again
- **THEN** the file is still present

#### Scenario: Root filesystem is disposable
- **WHEN** a file is created outside `/var` and the guest is restarted
- **THEN** the file is no longer present

### Requirement: Stable SSH host identity
The guest SHALL store its SSH server host key under `/var` so that restarts present the same host identity to clients.

#### Scenario: Host key survives a guest restart
- **WHEN** the guest's host key fingerprint is recorded, the guest is restarted, and a client connects again
- **THEN** the guest presents the same fingerprint

### Requirement: Portable guest runner
The flake SHALL expose the guest runner as a buildable package so the same guest configuration can be booted on another x86_64 Linux machine with KVM, without the hp600 host, when that machine provides a bridge named `br0` and the runner's `tap-up` script is run before `microvm-run`.

#### Scenario: Build and boot off-host
- **WHEN** `nix build .#test-runner` is run on another Linux machine, a `br0` bridge exists, `tap-up` is run, and the resulting runner is started
- **THEN** the guest boots with the same configuration and LAN address used on hp600
