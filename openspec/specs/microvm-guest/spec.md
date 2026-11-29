# microvm-guest Specification

## Purpose

A guest envelope can be declared on any site node, booted under qemu, accessed over SSH, and restarted without losing its persistent state; the guest definition depends only on site data, not on a specific host.

## Requirements

### Requirement: Declared guest resources
The test guest SHALL boot with 2 virtual CPUs and 1024 MB of RAM as declared in its configuration.

#### Scenario: Guest reports declared resources
- **WHEN** a root shell in the guest runs `nproc` and `free -m`
- **THEN** it reports 2 CPUs and approximately 1024 MB of memory

### Requirement: LAN network membership
The guest SHALL configure `eth0` with static `192.168.10.12/24`, use `192.168.10.1` as its default gateway, keep DHCP disabled, and have outbound TCP connectivity through the LAN.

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
- **WHEN** `nix build .#unbound-runner` is run on another Linux machine, a `br0` bridge exists, `tap-up` is run, and the resulting runner is started
- **THEN** the guest boots with the same configuration and LAN address used on hp600

### Requirement: Unbound DNS service
The guest SHALL run unbound on `192.168.10.12:53` and `127.0.0.1:53`, accept DNS over TCP and UDP from `192.168.10.0/24` and localhost, forward the root zone to `1.1.1.1` and `9.9.9.9`, and validate DNSSEC.

#### Scenario: LAN client resolves a public name
- **WHEN** a machine on `192.168.10.0/24` sends a DNS query for a public name to `192.168.10.12`
- **THEN** the guest answers through the configured forwarders

#### Scenario: DNSSEC validation rejects bogus data
- **WHEN** a client queries a name whose DNSSEC signature is deliberately broken
- **THEN** the guest returns SERVFAIL instead of an unvalidated answer

#### Scenario: Resolver answers over TCP and UDP
- **WHEN** the guest has finished booting
- **THEN** DNS queries to `192.168.10.12:53` succeed over both UDP and TCP

#### Scenario: Guest uses its own resolver
- **WHEN** a root shell in the guest resolves a public name through the system resolver
- **THEN** the lookup succeeds through the local unbound instance

### Requirement: Local DNS redirect
The resolver SHALL answer `app.d35c.net` with `192.168.10.23` from a local redirect zone and SHALL NOT forward that name to an upstream resolver.

#### Scenario: Local name resolves to the app host
- **WHEN** a LAN client queries `app.d35c.net` at `192.168.10.12`
- **THEN** the answer is `192.168.10.23`
