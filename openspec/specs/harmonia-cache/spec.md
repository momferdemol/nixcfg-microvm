# harmonia-cache Specification

## Purpose

Defines the Harmonia binary cache guest on tuf and how hosts publish, sign, trust, and consume packages through it.

## Requirements

### Requirement: Fixed-address Harmonia guest declaration

The system SHALL declare a `harmonia` guest under `tuf` with unique MAC `02:00:00:00:13:02` and fixed IPv4 address `192.168.10.26`, exposed as `.#tuf-harmonia-runner`. The guest SHALL configure that address statically with the site prefix length, default route and DNS from the site gateway, and DHCP disabled. Its site entry SHALL take the address from `site.dev.services.harmonia`, record the MAC, and declare no gateway or DNS record.

#### Scenario: Runner and guest are generated

- **WHEN** the site plan declares `tuf.harmonia` with its MAC and fixed address
- **THEN** the flake exposes `.#tuf-harmonia-runner` and the `tuf` host exposes a `harmonia` microVM

#### Scenario: Guest uses the fixed address

- **WHEN** the guest boots on tuf
- **THEN** `eth0` has `192.168.10.26/24`, the default route and DNS use the site gateway, and DHCP is disabled

#### Scenario: Site entry records the fixed address

- **WHEN** the site entry for `harmonia` is inspected
- **THEN** it contains MAC `02:00:00:00:13:02` and the fixed address from the dev service entry, but no gateway or DNS record

### Requirement: Harmonia guest resources and persistent state

The guest SHALL have 2 vCPUs, 1024 MiB of RAM, and a 4 GiB `/var` volume. The `/var` volume SHALL persist across guest restarts and generation replacement, preserving the SSH host key, Caddy certificate state, and agenix decryption identity. Cache contents SHALL come from the shared host store rather than the `/var` volume.

#### Scenario: Resource allocation is visible in the guest

- **WHEN** the guest is running
- **THEN** it reports 2 CPUs and approximately 1024 MiB of RAM, and `/var` is backed by the 4 GiB volume

#### Scenario: State survives replacement

- **WHEN** the guest is restarted or rebuilt
- **THEN** files under `/var`, including the SSH host key and Caddy state, remain present

### Requirement: Tuf-backed cache contents

The guest SHALL serve `tuf`'s host Nix store rather than a guest-local store. The host store and host Nix metadata database SHALL be exposed to the guest read-only, and packages added to `tuf`'s store SHALL become serveable without rebuilding or redeploying the guest.

#### Scenario: Copied packages become serveable

- **WHEN** a package closure is copied into `tuf`'s host store
- **THEN** the cache serves its narinfo and NAR without a guest redeploy

#### Scenario: Host store is read-only in the guest

- **WHEN** the guest attempts to write or delete files in its mounted Nix store
- **THEN** the operation fails and the host store is unchanged

### Requirement: Harmonia cache listener on loopback

The guest SHALL run Harmonia with its cache service bound to loopback TCP port `5000` from `site.dev.services.harmonia.port`, and SHALL serve cache metadata, narinfo, and NAR responses. TCP `5000` SHALL NOT be reachable from the LAN; the guest firewall SHALL allow only TCP `22`, `80`, and `443` in addition to the baseline.

#### Scenario: Cache metadata is served through Caddy

- **WHEN** a LAN client requests the cache metadata through the HTTPS site
- **THEN** Harmonia returns valid `nix-cache-info`, narinfo, and NAR responses

#### Scenario: Cache port is not exposed directly

- **WHEN** a LAN client attempts to connect to TCP 5000 on `192.168.10.26`
- **THEN** the connection is not served

### Requirement: Exact-name TLS and HTTPS ingress

The guest SHALL run Caddy to obtain and renew an ACME certificate for the exact name `harmonia.dev.d35c.net` only, using Route53 DNS-01 validation. Caddy SHALL terminate HTTPS on TCP 443, redirect plain HTTP on TCP 80 to HTTPS, and reverse-proxy requests to Harmonia on `127.0.0.1:5000`. It SHALL NOT request a wildcard certificate.

#### Scenario: Certificate matches the dev name

- **WHEN** a LAN client connects to `https://harmonia.dev.d35c.net`
- **THEN** the presented certificate is valid for `harmonia.dev.d35c.net`

#### Scenario: Plain HTTP redirects to HTTPS

- **WHEN** a LAN client requests `http://harmonia.dev.d35c.net`
- **THEN** Caddy redirects the request to HTTPS

#### Scenario: No wildcard certificate is requested

- **WHEN** the certificate configuration is inspected
- **THEN** it is scoped to `harmonia.dev.d35c.net`, not `*.dev.d35c.net`

### Requirement: Shared Route53 credential for guest Caddy

The Harmonia guest SHALL decrypt the shared agenix secret `route53.env` at activation using its persistent SSH host key, with mode `0400` owned by root, and supply it to Caddy as its environment file. Cleartext Route53 credentials SHALL NOT appear in tracked repository files or the Nix store.

#### Scenario: Guest decrypts the shared credential

- **WHEN** the guest activates with its persistent SSH host key
- **THEN** `/run/agenix/route53.env` is available to Caddy for Route53 authentication

#### Scenario: No cleartext credential is stored

- **WHEN** tracked repository files and rendered guest configuration are inspected
- **THEN** only ciphertext and a secret reference are present, not the IAM key values

### Requirement: Signed cache with agenix-managed key

The cache SHALL sign narinfo responses with a dedicated binary-cache signing key stored only in `nix/secrets/harmonia-signing-key.age`. The secret SHALL be decryptable by the administrative key and the Harmonia guest's persistent SSH host key, with its public key declared in the site plan. Cleartext key material SHALL NOT appear in tracked files or the Nix store.

#### Scenario: Signing key is decrypted at activation

- **WHEN** the guest activates with its persistent SSH host key and the encrypted signing secret
- **THEN** the signing key is available only to the Harmonia service context

#### Scenario: Served narinfo is signed

- **WHEN** Harmonia responds with narinfo for a cached path
- **THEN** the narinfo carries a signature verifiable with the public key in the site plan

### Requirement: Site hosts trust and use the cache

All three site hosts SHALL configure `https://harmonia.dev.d35c.net` as an additional Nix substituter and trust the cache public key, while retaining `https://cache.nixos.org/` and its public key. A host build SHALL substitute a cached custom package instead of rebuilding it, and SHALL reject unsigned or untrusted cache metadata.

#### Scenario: All hosts carry the cache configuration

- **WHEN** hp1, hp2, and tuf configurations are evaluated
- **THEN** each includes the Harmonia substituter and its trusted public key alongside the NixOS cache defaults

#### Scenario: Host rebuild substitutes a cached package

- **WHEN** hp2 rebuilds with a guest package whose output is in the Harmonia cache
- **THEN** Nix fetches the signed NAR from `harmonia.dev.d35c.net` instead of building the package

#### Scenario: Untrusted cache metadata is rejected

- **WHEN** the cache response is unsigned or signed by an untrusted key
- **THEN** the host does not substitute that path

### Requirement: Authorized upload path on tuf only

`tuf` SHALL trust both `root` and `operator` as Nix trusted users, and no other host SHALL add `operator` to its trusted users. With the administrative `operator` SSH key, a workstation SHALL be able to copy a built package closure into `tuf`'s store using the Nix SSH daemon protocol without root SSH.

#### Scenario: Operator is trusted only on tuf

- **WHEN** `tuf`, `hp1`, and `hp2` Nix settings are evaluated
- **THEN** `tuf` has trusted users `root` and `operator`, while `hp1` and `hp2` retain the default `root` only

#### Scenario: Workstation can copy a package to tuf

- **WHEN** a workstation runs `nix copy` over `ssh-ng` as `operator` to `tuf`
- **THEN** the package closure is added to `tuf`'s store and becomes available through Harmonia
