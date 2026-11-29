# microvm-guest Specification

## Purpose

A minimal NixOS test guest can be declared inline in the host flake, booted under qemu, accessed over SSH, and restarted without losing its persistent state.

## Requirements

### Requirement: Declared guest resources
The test guest SHALL boot with 2 virtual CPUs and 1024 MB of RAM as declared in its configuration.

#### Scenario: Guest reports declared resources
- **WHEN** a root shell in the guest runs `nproc` and `free -m`
- **THEN** it reports 2 CPUs and approximately 1024 MB of memory

### Requirement: User-mode networking
The guest SHALL obtain its network configuration by DHCP over qemu user-mode networking and SHALL have outbound TCP connectivity.

#### Scenario: Guest receives a slirp lease
- **WHEN** the guest finishes booting
- **THEN** its interface has address `10.0.2.15/24` and can reach a public TCP endpoint

### Requirement: SSH through the host
The guest SHALL run sshd, SHALL accept only public-key authentication for root, and SHALL be reachable on host loopback port `2222`.

#### Scenario: Key-based login through the forward
- **WHEN** an operator runs `ssh -p 2222 root@127.0.0.1` on the host with the authorized key
- **THEN** the guest grants a root shell

#### Scenario: Password authentication is refused
- **WHEN** a client attempts SSH password authentication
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
The flake SHALL expose the guest runner as a buildable package so the same guest configuration can be booted on another x86_64 Linux machine with KVM, without the hp600 host.

#### Scenario: Build and boot off-host
- **WHEN** `nix build .#test-runner` is run on another Linux machine and the resulting runner is started
- **THEN** the guest boots with the same configuration used on hp600
