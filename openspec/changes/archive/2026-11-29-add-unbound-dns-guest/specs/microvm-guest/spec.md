# Spec Delta

## ADDED Requirements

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

## MODIFIED Requirements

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

### Requirement: Portable guest runner
The flake SHALL expose the guest runner as a buildable package so the same guest configuration can be booted on another x86_64 Linux machine with KVM, without the hp600 host, when that machine provides a bridge named `br0` and the runner's `tap-up` script is run before `microvm-run`.

#### Scenario: Build and boot off-host
- **WHEN** `nix build .#unbound-runner` is run on another Linux machine, a `br0` bridge exists, `tap-up` is run, and the resulting runner is started
- **THEN** the guest boots with the same configuration and LAN address used on hp600
