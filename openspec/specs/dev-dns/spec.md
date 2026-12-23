# dev-dns Specification

## Purpose

Defines LAN-only local resolution for `dev.d35c.net` service names on hp1 and hp2, mapping each explicitly declared dev guest directly to its fixed address without a proxy hop or DNS role on tuf.

## Requirements

### Requirement: Structured site plan dev service definition

The site plan SHALL replace the unused scalar `dev` placeholder with a structured `dev` definition containing domain `dev.d35c.net` and a map of dev services with fixed addresses and ports, including `forgejo = 192.168.10.25:3000` and `harmonia = 192.168.10.26:5000`. DNS records and guest addressing SHALL derive from the same definition. IP `192.168.10.17` SHALL remain unused.

#### Scenario: Dev definition records the domain and Forgejo service

- **WHEN** the site plan is evaluated
- **THEN** `dev.domain` is `dev.d35c.net` and `dev.services.forgejo` provides address `192.168.10.25` and port `3000`

#### Scenario: Dev definition records the Harmonia service

- **WHEN** the site plan is evaluated
- **THEN** `dev.services.harmonia` provides address `192.168.10.26` and port `5000`

#### Scenario: Dev address is not the retired placeholder

- **WHEN** the dev services are inspected
- **THEN** no dev service uses `192.168.10.17` and the Forgejo and Harmonia guest entries use the addresses from the dev definition

#### Scenario: Future dev service uses the same structure

- **WHEN** another dev service entry is added to the site plan map
- **THEN** it declares its own fixed address and port in the same `dev.services` structure

### Requirement: Local dev zone on hp1 and hp2

Both hp1 and hp2 SHALL serve a private local unbound zone for `dev.d35c.net` containing explicit per-service A records, including `forgejo.dev.d35c.net` at `192.168.10.25` and `harmonia.dev.d35c.net` at `192.168.10.26`. The zone SHALL NOT use a wildcard redirect. Resolver listen addresses and LAN access control SHALL remain consistent with the existing node-local resolver role; host system resolver lists SHALL be configured explicitly by the site resolver capability rather than by unbound's implicit setting.

#### Scenario: Forgejo name resolves on hp1

- **WHEN** a LAN client queries the hp1 unbound resolver for `forgejo.dev.d35c.net`
- **THEN** unbound answers `192.168.10.25`

#### Scenario: Forgejo name resolves on hp2

- **WHEN** a LAN client queries the hp2 unbound resolver for `forgejo.dev.d35c.net`
- **THEN** unbound answers `192.168.10.25`

#### Scenario: Harmonia name resolves on hp1

- **WHEN** a LAN client queries the hp1 unbound resolver for `harmonia.dev.d35c.net`
- **THEN** unbound answers `192.168.10.26`

#### Scenario: Harmonia name resolves on hp2

- **WHEN** a LAN client queries the hp2 unbound resolver for `harmonia.dev.d35c.net`
- **THEN** unbound answers `192.168.10.26`

#### Scenario: Unknown dev name is not wildcarded

- **WHEN** a LAN client queries the hp1 or hp2 resolver for an undeclared name such as `other.dev.d35c.net`
- **THEN** the resolver does not answer it with a shared proxy or guest address

#### Scenario: Dev domain is treated as private

- **WHEN** either host's unbound configuration is evaluated
- **THEN** `dev.d35c.net` is a private domain answered from local data without DNSSEC validation

### Requirement: Direct resolution to the owning guest

Each `dev.d35c.net` record SHALL resolve directly to the fixed address of the guest that serves that name, SHALL NOT route through the `app.d35c.net` VIP `.16`, and SHALL NOT require changes to the proxy guests. Adding another tuf dev guest SHALL add an explicit dev record pointing at that guest's address.

#### Scenario: Forgejo resolves directly to the guest

- **WHEN** `forgejo.dev.d35c.net` is resolved through hp1 or hp2
- **THEN** it answers `192.168.10.25`, not the app VIP `192.168.10.16`

#### Scenario: Harmonia resolves directly to the guest

- **WHEN** `harmonia.dev.d35c.net` is resolved through hp1 or hp2
- **THEN** it answers `192.168.10.26`, not the app VIP `192.168.10.16`

#### Scenario: Proxy guests do not serve dev names

- **WHEN** the proxy guest configuration and upstream maps are inspected
- **THEN** they contain no `dev.d35c.net` certificate, host matcher, or dev upstream

#### Scenario: Additional dev guest gets a direct record

- **WHEN** a future guest such as `builder` is declared on tuf with its own fixed address
- **THEN** hp1 and hp2 resolve `builder.dev.d35c.net` directly to that guest's address without changing the proxy guests or using a wildcard certificate

### Requirement: Tuf carries no DNS role

The tuf host SHALL NOT import the app DNS module or enable the DNS role, and SHALL NOT run a resolver for dev names. The dev records SHALL be served only by the hp1 and hp2 unbound instances.

#### Scenario: Tuf evaluates without DNS roles

- **WHEN** the `tuf` host configuration is evaluated
- **THEN** the DNS role and app DNS module are not enabled on tuf

#### Scenario: Dev resolution remains available from hp1 and hp2

- **WHEN** a client queries hp1 or hp2 for a declared dev service
- **THEN** resolution succeeds without querying any resolver on tuf
