# jellyfin-guest Specification

## Purpose

Defines the Jellyfin media-server guest on hp1: its fixed LAN identity, resource allocation, read-only media source, software-transcoding service, persistent state, and LAN access.

## Requirements

### Requirement: Fixed-address Jellyfin guest declaration

The system SHALL declare a `jellyfin` guest under `hp1` with a unique MAC and fixed IPv4 address `192.168.10.23`, and SHALL expose it as the flake package `.#hp1-jellyfin-runner`. The guest SHALL configure that address statically with the site prefix length, default route and DNS from the site gateway, and DHCP disabled. The guest's site entry SHALL record its MAC, fixed address, and optional tap.

#### Scenario: Runner and guest are generated

- **WHEN** the site plan declares `hp1.jellyfin` with a MAC and fixed address
- **THEN** the flake exposes `.#hp1-jellyfin-runner` and the host exposes a `jellyfin` microVM

#### Scenario: Guest uses the fixed address

- **WHEN** the guest boots on hp1
- **THEN** `eth0` has `192.168.10.23/24`, the default route and DNS use the site gateway, and DHCP is disabled

#### Scenario: Site entry records the fixed address

- **WHEN** the site entry for `jellyfin` is inspected
- **THEN** it contains a MAC, fixed address `192.168.10.23`, and optional tap, but no gateway or DNS record

### Requirement: Guest resources and persistent state

The guest SHALL be configured with 4 vCPUs, 4 GiB of RAM, and a 64 GiB `/var` volume. The `/var` volume SHALL persist across guest restarts and replacement of the guest's NixOS generation.

#### Scenario: Resource allocation is visible in the guest

- **WHEN** the guest is running
- **THEN** it reports 4 CPUs and approximately 4 GiB of RAM, and `/var` is backed by the 64 GiB volume

#### Scenario: State survives replacement

- **WHEN** the guest is restarted or rebuilt
- **THEN** files under `/var`, including Jellyfin state and the SSH host key, remain present

### Requirement: Read-only video share

The guest SHALL mount the site's `video` share from `site.nas` at `/mnt/video` using NFSv4.1, read-only and on demand. Guest boot and Jellyfin startup SHALL NOT require the NAS to be reachable.

#### Scenario: Media is readable while the NAS is online

- **WHEN** the NAS is reachable and the guest accesses `/mnt/video`
- **THEN** the export is mounted and its media files are readable

#### Scenario: NAS outage does not block boot

- **WHEN** the guest boots while the NAS is unreachable
- **THEN** the guest reaches multi-user mode and Jellyfin starts, and an access to `/mnt/video` fails without delaying boot

#### Scenario: Media cannot be modified

- **WHEN** a process in the guest attempts to write to `/mnt/video`
- **THEN** the write fails because the mount is read-only

### Requirement: Software transcoding

Jellyfin SHALL run with hardware acceleration disabled and software transcoding limited to four threads, using the `veryfast` preset, transcode throttling, and segment deletion. The encoding configuration SHALL be derived from the declared guest configuration.

#### Scenario: Web interface and software transcode work

- **WHEN** Jellyfin plays a file that requires transcoding
- **THEN** the transcode runs on the guest's CPUs without a GPU device or PCI passthrough

#### Scenario: Declared encoding settings are applied

- **WHEN** the guest starts or Jellyfin restarts
- **THEN** the encoding configuration matches the declared four-thread, `veryfast`, throttled settings

### Requirement: State is separated from media

Jellyfin configuration, library metadata, artwork, cache, and transcode scratch SHALL reside on the guest's `/var` volume. The guest SHALL NOT write generated state to `/mnt/video`.

#### Scenario: Library scan leaves the share unchanged

- **WHEN** Jellyfin scans `/mnt/video` and stores metadata
- **THEN** the media share remains unchanged and the generated files appear under `/var`

#### Scenario: Generated state survives replacement

- **WHEN** the guest is rebuilt and Jellyfin starts again
- **THEN** its configuration, library database, and metadata are still available from `/var`

### Requirement: LAN access on the fixed address

The guest SHALL serve the Jellyfin web interface on TCP 8096 at its fixed LAN address `192.168.10.23`. TCP 8096 SHALL be open from the site LAN, and direct access SHALL NOT require host port forwarding, a DHCP reservation, or a static address beyond the guest entry. The guest MAY also be reached through the app edge proxy.

#### Scenario: A LAN client reaches Jellyfin

- **WHEN** a client on the site LAN opens `http://192.168.10.23:8096`
- **THEN** the Jellyfin web interface responds

#### Scenario: Fixed address keeps the service reachable

- **WHEN** the guest restarts or is rebuilt
- **THEN** `eth0` retains `192.168.10.23` and the Jellyfin interface remains available there without a DHCP lease or repository or DNS change

#### Scenario: No GPU or passthrough is required

- **WHEN** the guest runs on hp1 without IOMMU or VFIO configuration
- **THEN** Jellyfin starts and serves the web interface

#### Scenario: Guest is reachable through the app edge

- **WHEN** a LAN client requests `https://jellyfin.app.d35c.net`
- **THEN** the edge proxy forwards the request to `192.168.10.23` on TCP 8096
