# Spec Delta

## Purpose

A site node can run the LAN DNS role: a forwarding, DNSSEC-validating resolver with a local redirect zone and LAN-scoped access.

## ADDED Requirements

### Requirement: Node-local DNS role
The DNS role SHALL run on a site node as a NixOS service and SHALL NOT require a microvm guest, guest tap, or guest volume.

#### Scenario: hp600 serves DNS without a guest
- **WHEN** hp600 boots with the DNS role enabled and no guests declared
- **THEN** unbound is active on hp600 and no `microvm@` service is required for DNS

#### Scenario: Second node can enable the role
- **WHEN** hp601 boots with the DNS role enabled
- **THEN** hp601 serves DNS on its site address `192.168.10.13`

### Requirement: Resolver listeners
The resolver SHALL accept DNS queries on `127.0.0.1` and the node's site address over both UDP and TCP.

#### Scenario: Local query
- **WHEN** a root shell on hp600 runs `dig @127.0.0.1 example.com`
- **THEN** the query succeeds

#### Scenario: LAN query over UDP and TCP
- **WHEN** a machine on `192.168.10.0/24` sends a DNS query to `192.168.10.11:53` over UDP or TCP
- **THEN** the resolver answers

### Requirement: LAN access policy
The resolver SHALL allow queries from `127.0.0.0/8` and `192.168.10.0/24` and SHALL reject queries from other sources.

#### Scenario: LAN client allowed
- **WHEN** a client in `192.168.10.0/24` queries the node resolver
- **THEN** the query is accepted

#### Scenario: Non-LAN source refused
- **WHEN** a source outside the allowed networks queries the resolver
- **THEN** the query is refused by the resolver or the node firewall

### Requirement: Upstream forwarding
The resolver SHALL forward the root zone to `1.1.1.1`, `9.9.9.9`, and `208.67.222.222`.

#### Scenario: Public name resolves through upstreams
- **WHEN** a LAN client queries a public name at the node resolver
- **THEN** the answer is obtained through one of the three configured upstreams

### Requirement: DNSSEC validation
The resolver SHALL validate DNSSEC using the root trust anchor and SHALL return SERVFAIL for bogus signatures.

#### Scenario: Bogus signature rejected
- **WHEN** a client queries `dnssec-failed.org` at the node resolver
- **THEN** the resolver returns SERVFAIL

### Requirement: Local redirect zone
The resolver SHALL answer `app.d35c.net` with `192.168.10.23` from a local redirect zone and SHALL NOT forward that name upstream.

#### Scenario: Local name resolves
- **WHEN** a LAN client queries `app.d35c.net` at the node resolver
- **THEN** the answer is `192.168.10.23`

### Requirement: DNS firewall exposure
The node SHALL allow TCP and UDP port 53 from the site LAN and SHALL keep other services' firewall policy unchanged.

#### Scenario: DNS reachable from LAN
- **WHEN** a LAN client sends a DNS query to the node's site address on port 53
- **THEN** the node accepts the packet

### Requirement: Resolver readiness after boot
The resolver SHALL start only after the node's network is online so it can bind the site address.

#### Scenario: Resolver after reboot
- **WHEN** the node completes booting
- **THEN** unbound is active and listening on the site address

### Requirement: Staged cutover
The node SHALL serve DNS at its site address while the host and LAN clients continue to use `192.168.10.1` until a later change.

#### Scenario: Resolver staged without cutover
- **WHEN** hp600 boots with the DNS role enabled
- **THEN** `dig @192.168.10.11` works and the host's configured resolver and LAN DHCP remain `192.168.10.1`
