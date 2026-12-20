# karakeep-guest Specification

## Purpose

Defines the Karakeep bookmark manager guest on hp1: its fixed LAN identity, resource allocation, persistent state, service configuration, generated-secret handling, TCP 3000 listener, and access from the LAN and the app edge.

## Requirements

### Requirement: Fixed-address Karakeep guest declaration

The system SHALL declare a `karakeep` guest under `hp1` with a unique MAC and fixed IPv4 address `192.168.10.22`, and SHALL expose it as `.#hp1-karakeep-runner`. The guest SHALL configure that address statically with the site prefix length, default route and DNS from the site gateway, and DHCP disabled. The guest's site entry SHALL record its MAC and fixed address.

#### Scenario: Runner and guest are generated

- **WHEN** the site plan declares `hp1.karakeep` with a MAC and fixed address
- **THEN** the flake exposes `.#hp1-karakeep-runner` and the host exposes a `karakeep` microVM

#### Scenario: Guest uses the fixed address

- **WHEN** the guest boots on hp1
- **THEN** `eth0` has `192.168.10.22/24`, the default route and DNS use the site gateway, and DHCP is disabled

#### Scenario: Site entry records the fixed address

- **WHEN** the site entry for `karakeep` is inspected
- **THEN** it contains a MAC and fixed address `192.168.10.22`, but no gateway or DNS record

### Requirement: Karakeep guest resources and persistent state

The guest SHALL have 2 vCPUs, 3072 MiB of RAM, and a 16 GiB `/var` volume. The `/var` volume SHALL persist across guest restarts and replacement of the guest's NixOS generation, preserving Karakeep's database, stored assets, generated settings, and SSH host key.

#### Scenario: Resource allocation is visible in the guest

- **WHEN** the guest is running
- **THEN** it reports 2 CPUs and approximately 3072 MiB of RAM, and `/var` is backed by the 16 GiB volume

#### Scenario: State survives replacement

- **WHEN** the guest is restarted or rebuilt
- **THEN** files under `/var`, including Karakeep data, settings, and the SSH host key, remain present

### Requirement: Karakeep service configuration

Karakeep SHALL run with its Meilisearch full-text search service and headless browser crawler enabled, with `NEXTAUTH_URL` set to `https://karakeep.app.d35c.net` and the new-release check disabled. AI inference credentials SHALL NOT be required, and automatic AI tagging SHALL remain unconfigured unless added later.

#### Scenario: Web and supporting services start

- **WHEN** the guest boots
- **THEN** the Karakeep web, worker, browser, and Meilisearch services start and the web interface serves the application

#### Scenario: Application URL uses the edge name

- **WHEN** the Karakeep web service runs
- **THEN** generated links and authentication cookies use `https://karakeep.app.d35c.net`

#### Scenario: AI tagging is not configured

- **WHEN** the guest starts without inference credentials
- **THEN** Karakeep remains operational and skips automatic AI tagging

### Requirement: Karakeep generated secret handling

On first initialization, the NixOS Karakeep module SHALL generate `NEXTAUTH_SECRET` and `MEILI_MASTER_KEY` into `/var/lib/karakeep/settings.env`, owned by the Karakeep service user with owner-only permissions. Cleartext secrets SHALL NOT appear in tracked repository files or the Nix store, and the generated values SHALL persist across guest restarts and rebuilds.

#### Scenario: First boot generates persistent settings

- **WHEN** the guest initializes with an empty `/var`
- **THEN** `/var/lib/karakeep/settings.env` is created with generated secret values readable only by the Karakeep service user

#### Scenario: Secrets survive rebuild

- **WHEN** the guest is restarted or its NixOS generation is replaced
- **THEN** the existing `settings.env` values are reused rather than regenerated

#### Scenario: No cleartext secret is stored in configuration

- **WHEN** tracked repository files and the rendered guest configuration are inspected
- **THEN** no cleartext Karakeep authentication or Meilisearch key is present

### Requirement: Karakeep listener on the fixed address

The guest SHALL serve the Karakeep web interface on TCP 3000 at its fixed LAN address `192.168.10.22` and SHALL allow TCP 3000 from the site LAN in addition to the baseline SSH port. Supporting services SHALL NOT expose their internal ports on the LAN.

#### Scenario: Web listener responds on port 3000

- **WHEN** a LAN client connects to `http://192.168.10.22:3000`
- **THEN** the Karakeep web interface responds

#### Scenario: Supporting services stay internal

- **WHEN** a LAN client connects to the Meilisearch or browser debugging port on `192.168.10.22`
- **THEN** the connection is not served

#### Scenario: Fixed address keeps the service reachable

- **WHEN** the guest restarts or is rebuilt
- **THEN** `eth0` retains `192.168.10.22` and the Karakeep web interface remains available there on TCP 3000 without a DHCP lease or repository or DNS change

### Requirement: Karakeep access through the app edge

The site edge SHALL publish Karakeep at `https://karakeep.app.d35c.net` by forwarding requests to the fixed guest address `192.168.10.22` on TCP 3000. The wildcard app DNS zone SHALL NOT require a per-service record change.

#### Scenario: Guest is reachable through the app edge

- **WHEN** a LAN client requests `https://karakeep.app.d35c.net`
- **THEN** the edge proxy forwards the request to `192.168.10.22` on TCP 3000 and returns the Karakeep interface

#### Scenario: No per-service DNS record is needed

- **WHEN** `karakeep.app.d35c.net` is resolved through a site resolver
- **THEN** the wildcard app zone answers with the edge VIP without a Karakeep-specific DNS record
