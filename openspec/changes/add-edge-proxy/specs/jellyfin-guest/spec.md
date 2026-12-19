# Spec Delta

## MODIFIED Requirements

### Requirement: Jellyfin guest declaration

The system SHALL declare a `jellyfin` guest under `hp1` with a unique MAC and SHALL expose it as the flake package `.#hp1-jellyfin-runner`. The guest SHALL obtain its address, default route, and DNS servers from DHCP. The guest's site entry SHALL contain only its MAC and optional tap; a stable service endpoint MAY appear in the site edge configuration.

#### Scenario: Runner and guest are generated

- **WHEN** the site plan declares `hp1.jellyfin` with a MAC
- **THEN** the flake exposes `.#hp1-jellyfin-runner` and the host exposes a `jellyfin` microVM

#### Scenario: Guest receives a DHCP lease

- **WHEN** the guest boots on hp1
- **THEN** `eth0` has an address, default route, and DNS servers from the LAN DHCP service

#### Scenario: No static guest address is recorded

- **WHEN** the site entry for `jellyfin` is inspected
- **THEN** it contains a MAC and optional tap, but no address, gateway, or DNS record

### Requirement: LAN access on the DHCP address

The guest SHALL serve the Jellyfin web interface on TCP 8096 at its LAN address. TCP 8096 SHALL be open from the site LAN, and direct access SHALL NOT require host port forwarding or a static address in the guest entry. The guest MAY also be reached through the app edge proxy.

#### Scenario: A LAN client reaches Jellyfin

- **WHEN** a client on the site LAN opens `http://<guest-lease-address>:8096`
- **THEN** the Jellyfin web interface responds

#### Scenario: A new lease keeps the service reachable

- **WHEN** the guest receives a different address from DHCP
- **THEN** the Jellyfin interface is available on the new address without a repository or DNS change

#### Scenario: No GPU or passthrough is required

- **WHEN** the guest runs on hp1 without IOMMU or VFIO configuration
- **THEN** Jellyfin starts and serves the web interface

#### Scenario: Guest is reachable through the app edge

- **WHEN** a LAN client requests `https://jellyfin.app.d35c.net`
- **THEN** the edge proxy forwards the request to the guest on TCP 8096
