# freshrss-guest Specification

## Purpose

Defines the FreshRSS RSS reader guest on hp1: its fixed LAN identity, resource allocation, persistent state, agenix-backed web authentication, TCP 5000 listener, and access from the LAN and the app edge.

## Requirements

### Requirement: Fixed-address FreshRSS guest declaration

The system SHALL declare a `freshrss` guest under `hp1` with a unique MAC and fixed IPv4 address `192.168.10.24`, and SHALL expose it as `.#hp1-freshrss-runner`. The guest SHALL configure that address statically with the site prefix length, default route and DNS from the site gateway, and DHCP disabled. The guest's site entry SHALL record its MAC, fixed address, and optional tap.

#### Scenario: Runner and guest are generated

- **WHEN** the site plan declares `hp1.freshrss` with a MAC and fixed address
- **THEN** the flake exposes `.#hp1-freshrss-runner` and the host exposes a `freshrss` microVM

#### Scenario: Guest uses the fixed address

- **WHEN** the guest boots on hp1
- **THEN** `eth0` has `192.168.10.24/24`, the default route and DNS use the site gateway, and DHCP is disabled

#### Scenario: Site entry records the fixed address

- **WHEN** the site entry for `freshrss` is inspected
- **THEN** it contains a MAC, fixed address `192.168.10.24`, and optional tap, but no gateway or DNS record

### Requirement: FreshRSS guest resources and persistent state

The guest SHALL have 1 vCPU, 1024 MiB of RAM, and an 8 GiB `/var` volume. The `/var` volume SHALL persist across guest restarts and replacement of the guest's NixOS generation, preserving FreshRSS configuration, its SQLite database, and its SSH host key.

#### Scenario: Resource allocation is visible in the guest

- **WHEN** the guest is running
- **THEN** it reports 1 CPU and approximately 1024 MiB of RAM, and `/var` is backed by the 8 GiB volume

#### Scenario: State survives replacement

- **WHEN** the guest is restarted or rebuilt
- **THEN** files under `/var`, including FreshRSS data and the SSH host key, remain present

### Requirement: FreshRSS UI authentication

FreshRSS SHALL serve its web UI using SQLite storage with form authentication whose default account is `freshrss` and whose password is supplied from the secret store. The FreshRSS API SHALL remain disabled.

#### Scenario: Default user logs in with the stored password

- **WHEN** a user opens the FreshRSS UI and submits the `freshrss` account with the password from the secret store
- **THEN** form authentication accepts the login and the reader interface is shown

#### Scenario: API access is not enabled

- **WHEN** a client attempts to use the FreshRSS API
- **THEN** API access is not enabled

#### Scenario: Password is not stored in cleartext configuration

- **WHEN** tracked repository files, the Nix store configuration, and the rendered guest configuration are inspected
- **THEN** only the age-encrypted secret and a secret file reference are present, not the cleartext password

### Requirement: FreshRSS credential secret handling

The FreshRSS password SHALL be stored only as an agenix-encrypted secret in `nix/secrets/freshrss-password.age`, decryptable by the administrative key and the guest's persistent SSH host key. The decrypted file SHALL be readable only by the FreshRSS service context.

#### Scenario: Guest decrypts the secret at activation

- **WHEN** the guest activates with its persistent SSH host key and the encrypted secret
- **THEN** the decrypted password file is available to the FreshRSS configuration service

#### Scenario: Secret permissions are service-scoped

- **WHEN** the guest is running
- **THEN** the decrypted secret is owned by the FreshRSS service user with mode `0400`

### Requirement: FreshRSS listener on the fixed address

The guest SHALL serve FreshRSS on TCP 5000 at its fixed LAN address `192.168.10.24` and SHALL allow TCP 5000 from the site LAN in addition to the baseline SSH port. The guest SHALL NOT serve HTTP on TCP 80.

#### Scenario: UI responds on port 5000

- **WHEN** a LAN client opens `http://192.168.10.24:5000`
- **THEN** the FreshRSS interface responds

#### Scenario: Port 80 remains unused

- **WHEN** a LAN client attempts to connect to TCP 80 on `192.168.10.24`
- **THEN** the connection is not served

#### Scenario: Fixed address keeps the service reachable

- **WHEN** the guest restarts or is rebuilt
- **THEN** `eth0` retains `192.168.10.24` and the FreshRSS interface remains available there on TCP 5000 without a DHCP lease or repository or DNS change

### Requirement: FreshRSS access through the app edge

The site edge SHALL publish FreshRSS at `https://freshrss.app.d35c.net` by forwarding requests to the fixed guest address `192.168.10.24` on TCP 5000. The wildcard app DNS zone SHALL NOT require a per-service record change.

#### Scenario: Guest is reachable through the app edge

- **WHEN** a LAN client requests `https://freshrss.app.d35c.net`
- **THEN** the edge proxy forwards the request to `192.168.10.24` on TCP 5000 and returns the FreshRSS interface

#### Scenario: No per-service DNS record is needed

- **WHEN** `freshrss.app.d35c.net` is resolved through a site resolver
- **THEN** the wildcard app zone answers with the edge VIP without a FreshRSS-specific DNS record
