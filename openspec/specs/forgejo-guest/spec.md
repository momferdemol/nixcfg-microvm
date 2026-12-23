# forgejo-guest Specification

## Purpose

Defines the personal Forgejo guest on tuf: its fixed LAN identity, resources, single-user service configuration, guest-local HTTPS certificate and routing, secret handling, and direct SSH access.

## Requirements

### Requirement: Fixed-address Forgejo guest declaration

The system SHALL declare a `forgejo` guest under `tuf` with unique MAC `02:00:00:00:13:01` and fixed IPv4 address `192.168.10.25`, exposed as `.#tuf-forgejo-runner`. The guest SHALL configure that address statically with the site prefix length, default route and DNS from the site gateway, and DHCP disabled. The guest's site entry SHALL record its MAC and fixed address.

#### Scenario: Runner and guest are generated

- **WHEN** the site plan declares `tuf.forgejo` with a MAC and fixed address
- **THEN** the flake exposes `.#tuf-forgejo-runner` and the `tuf` host exposes a `forgejo` microVM

#### Scenario: Guest uses the fixed address

- **WHEN** the guest boots on tuf
- **THEN** `eth0` has `192.168.10.25/24`, the default route and DNS use the site gateway, and DHCP is disabled

#### Scenario: Site entry records the fixed address

- **WHEN** the site entry for `forgejo` is inspected
- **THEN** it contains MAC `02:00:00:00:13:01` and fixed address `192.168.10.25`, but no gateway or DNS record

### Requirement: Forgejo guest resources and persistent state

The guest SHALL have 2 vCPUs, 3072 MiB of RAM, and a 32 GiB `/var` volume. The `/var` volume SHALL persist across guest restarts and replacement of the guest's NixOS generation, preserving repositories, the SQLite database, generated Forgejo secrets, Caddy certificate state, and the SSH host key.

#### Scenario: Resource allocation is visible in the guest

- **WHEN** the guest is running
- **THEN** it reports 2 CPUs and approximately 3072 MiB of RAM, and `/var` is backed by the 32 GiB volume

#### Scenario: State survives replacement

- **WHEN** the guest is restarted or rebuilt
- **THEN** files under `/var`, including repositories, database, Caddy state, and the SSH host key, remain present

### Requirement: Forgejo service and single-user authentication

The guest SHALL run `services.forgejo` with the rolling `pkgs.forgejo` package and SQLite storage, using `forgejo.dev.d35c.net` as its domain and `https://forgejo.dev.d35c.net/` as its root URL. Forgejo SHALL listen on loopback TCP 3000, disable registration, and support local username/password login for a single manually created admin account.

#### Scenario: Forgejo starts with SQLite

- **WHEN** the guest boots
- **THEN** the Forgejo service starts against the SQLite database on `/var` and serves the application

#### Scenario: Public URLs use the dev name

- **WHEN** the Forgejo service runs
- **THEN** generated links and authentication use `https://forgejo.dev.d35c.net/`

#### Scenario: Registration is closed

- **WHEN** a client attempts to self-register an account
- **THEN** registration is not available

#### Scenario: Admin logs in with username and password

- **WHEN** the manually created admin account submits its username and password through the HTTPS site
- **THEN** Forgejo accepts the local login

#### Scenario: Single admin account is not stored in configuration

- **WHEN** tracked repository files and the rendered guest configuration are inspected
- **THEN** no cleartext admin password is present

### Requirement: Forgejo generated secret handling

On first initialization, the Forgejo secret bootstrap SHALL generate `SECRET_KEY`, `JWT_SECRET`, and `INTERNAL_TOKEN` under `/var/lib/forgejo/custom/conf/` readable only by the Forgejo service user, and SHALL reuse them across restarts and rebuilds. Cleartext values SHALL NOT appear in tracked repository files or the Nix store.

#### Scenario: First boot generates persistent secrets

- **WHEN** the guest initializes with an empty `/var`
- **THEN** the Forgejo secret files are created with generated values readable only by the Forgejo service user

#### Scenario: Secrets survive rebuild

- **WHEN** the guest is restarted or its NixOS generation is replaced
- **THEN** the existing generated secret values are reused rather than regenerated

### Requirement: Exact-name TLS certificate on the guest

The guest SHALL run Caddy to obtain and renew an ACME certificate for the exact name `forgejo.dev.d35c.net` only, using Route53 DNS-01 validation. Certificate issuance SHALL require only outbound HTTPS and Route53 access, SHALL NOT require a public A record or inbound WAN access, and SHALL NOT use a wildcard certificate.

#### Scenario: Certificate matches the dev name

- **WHEN** a LAN client connects to `https://forgejo.dev.d35c.net`
- **THEN** the presented certificate is valid for `forgejo.dev.d35c.net`

#### Scenario: Issuance uses only outbound access and Route53

- **WHEN** the guest starts with a valid Route53 credential and outbound HTTPS access
- **THEN** Caddy completes DNS-01 validation and obtains the certificate without inbound WAN traffic or a public A record

#### Scenario: No wildcard certificate is requested

- **WHEN** the certificate configuration is inspected
- **THEN** it is scoped to `forgejo.dev.d35c.net`, not `*.dev.d35c.net`

### Requirement: Guest-local HTTPS ingress and port exposure

Caddy on the guest SHALL terminate HTTPS on TCP 443, redirect plain HTTP on TCP 80 to HTTPS, and reverse-proxy `forgejo.dev.d35c.net` to Forgejo on `127.0.0.1:3000`. The guest firewall SHALL allow TCP 80 and 443 in addition to the baseline SSH port and SHALL NOT expose TCP 3000 on the LAN.

#### Scenario: HTTPS site is served through the guest

- **WHEN** a LAN client requests `https://forgejo.dev.d35c.net`
- **THEN** Caddy forwards the request to `127.0.0.1:3000` and returns the Forgejo interface

#### Scenario: Plain HTTP redirects to HTTPS

- **WHEN** a LAN client requests `http://forgejo.dev.d35c.net`
- **THEN** Caddy redirects the request to HTTPS

#### Scenario: Forgejo port is not exposed

- **WHEN** a LAN client attempts to connect to TCP 3000 on `192.168.10.25`
- **THEN** the connection is not served

### Requirement: Shared Route53 credential secret handling

The guest's Route53 credential SHALL be stored only in the shared agenix-encrypted secret `nix/secrets/route53.env.age` reused with the proxy guests and the Harmonia cache guest, decryptable by the administrative keys, both proxy guests' persistent SSH host keys, the Forgejo guest's persistent SSH host key, and the Harmonia guest's persistent SSH host key. No separate Forgejo or Harmonia Route53 secret file SHALL exist, and the decrypted environment file SHALL be readable only by the Caddy service context.

#### Scenario: Guest decrypts shared credential at activation

- **WHEN** the guest activates with its persistent SSH host key and the shared Route53 secret
- **THEN** the decrypted `/run/agenix/route53.env` environment file is available to Caddy for Route53 authentication

#### Scenario: Secret recipients include the guest host key

- **WHEN** `nix/secrets/agenix-rules.nix` is inspected
- **THEN** the `route53.env.age` recipient list contains the administrative keys, both proxy guest host keys, the Forgejo guest host key, and the Harmonia guest host key, and no separate Forgejo or Harmonia Route53 secret file exists

#### Scenario: Cleartext is not stored in the repository or Nix store

- **WHEN** the repository and rendered guest configuration are inspected
- **THEN** only ciphertext and a secret file reference are present, not the IAM key values

### Requirement: Git over SSH on the direct dev hostname

The guest SHALL serve git over SSH on TCP 22 using the shared OpenSSH daemon as the `forgejo` service user, while root administrative SSH remains key-only. Because `forgejo.dev.d35c.net` resolves directly to the guest, SSH clone URLs SHALL use that same hostname and the standard SSH port.

#### Scenario: Git clone works over SSH

- **WHEN** a LAN client with a registered Forgejo SSH key runs `git clone forgejo@forgejo.dev.d35c.net:user/repo.git`
- **THEN** the connection reaches the guest's OpenSSH on TCP 22 and clones the repository

#### Scenario: Administrative SSH remains key-only

- **WHEN** a client attempts password authentication as root over SSH
- **THEN** authentication is refused and only registered administrative keys are accepted

#### Scenario: Dev name reaches the guest directly

- **WHEN** `forgejo.dev.d35c.net` is resolved on a site resolver
- **THEN** it answers `192.168.10.25` and both HTTPS and SSH reach the guest without a proxy hop
