# edge-proxy Specification

## Purpose

Defines the two-node `app.d35c.net` edge: shared site edge configuration, local DNS on both hosts, HA proxy guests sharing a floating VIP, wildcard TLS via Route53 DNS-01, Route53 credential secrets, and forwarding to configured service upstreams.

## Requirements

### Requirement: Shared app edge definition

The site plan SHALL define the app edge with domain `app.d35c.net`, VIP `192.168.10.16`, fixed out-of-DHCP-scope proxy management addresses `192.168.10.18` for hp1 and `192.168.10.19` for hp2, and a named upstream map containing `jellyfin = "192.168.10.23:8096"`, `freshrss = "192.168.10.24:5000"`, and `karakeep = "192.168.10.22:3000"`. The endpoints SHALL match the fixed addresses of their guests. Host DNS and proxy configuration SHALL derive from this shared definition.

#### Scenario: Site consumers use one definition

- **WHEN** the site configuration is evaluated
- **THEN** hp1 and hp2 DNS records, both proxy guests, the Jellyfin, FreshRSS, and Karakeep routes, and the Jellyfin, FreshRSS, and Karakeep guest entries reference the same domain, VIP, management addresses, fixed guest addresses, and upstream map

#### Scenario: Jellyfin upstream is defined in the site plan

- **WHEN** the edge's Jellyfin upstream is read
- **THEN** it is `192.168.10.23:8096`, matching the Jellyfin guest's fixed address

#### Scenario: FreshRSS upstream is defined in the site plan

- **WHEN** the edge's FreshRSS upstream is read
- **THEN** it is `192.168.10.24:5000`, matching the FreshRSS guest's fixed address

#### Scenario: Karakeep upstream is defined in the site plan

- **WHEN** the edge's Karakeep upstream is read
- **THEN** it is `192.168.10.22:3000`, matching the Karakeep guest's fixed address

### Requirement: Local app DNS on both hosts

Both hp1 and hp2 SHALL run unbound with the same private `app.d35c.net` local zone, resolving `app.d35c.net` and every subdomain such as `jellyfin.app.d35c.net` to the VIP `192.168.10.16` for the site LAN. Router and client resolver settings SHALL remain external to the repository.

#### Scenario: App name resolves on hp1

- **WHEN** a LAN client queries the hp1 unbound resolver for `app.d35c.net`
- **THEN** unbound answers `192.168.10.16`

#### Scenario: Subdomain resolves on hp2

- **WHEN** a LAN client queries the hp2 unbound resolver for `jellyfin.app.d35c.net`
- **THEN** unbound answers `192.168.10.16`

#### Scenario: DNS survives loss of one host

- **WHEN** hp1 is unavailable and a client is configured to use the hp2 resolver
- **THEN** `app.d35c.net` and its subdomains still resolve to `192.168.10.16`

#### Scenario: Resolver stays scoped to the site

- **WHEN** either host starts its unbound role
- **THEN** unbound listens on localhost and that host's site address, allows the site LAN, and does not become the host's system resolver

### Requirement: Guest fixed IPv4 addressing

Guest site entries SHALL support choosing between DHCP, the default when no address is given, and a fixed IPv4 `address`. A fixed-address guest SHALL configure that address on `eth0` with the site prefix length, default route via the site gateway, DNS from the site gateway, and DHCP disabled.

#### Scenario: Guest without an address uses DHCP

- **WHEN** a guest entry omits `address`
- **THEN** the guest obtains its address, default route, and DNS servers from DHCP

#### Scenario: Guest with a fixed address uses it statically

- **WHEN** a guest entry provides an `address`
- **THEN** `eth0` has that address with the site prefix length, the default route and DNS use the site gateway, and DHCP is disabled on the guest

### Requirement: Proxy guest declaration and management addresses

The site SHALL declare a `proxy` guest on both hp1 and hp2 with unique MACs and fixed guest addresses from the shared edge definition, and SHALL expose them as `.#hp1-proxy-runner` and `.#hp2-proxy-runner`. The hp1 guest SHALL have fixed `192.168.10.18` and the hp2 guest fixed `192.168.10.19`; these addresses are outside the router DHCP scope and SHALL NOT depend on DHCP.

#### Scenario: Runner and guest are generated on both hosts

- **WHEN** the site plan declares `proxy` under hp1 and hp2 with unique MACs
- **THEN** the flake exposes `.#hp1-proxy-runner` and `.#hp2-proxy-runner` and each host exposes a `proxy` microVM

#### Scenario: Management addresses are fixed

- **WHEN** either proxy guest boots
- **THEN** hp1 proxy `eth0` has `192.168.10.18/24` and hp2 proxy `eth0` has `192.168.10.19/24` without a DHCP lease

### Requirement: Proxy guest resources and persistent state

Each proxy guest SHALL have 1 vCPU, 512 MiB of RAM, and a persistent `/var` volume. The volume SHALL preserve the SSH host key, secret decryption identity, and proxy certificate and account state across restarts and guest generation changes.

#### Scenario: Resources are visible in the guest

- **WHEN** a proxy guest is running
- **THEN** it reports 1 CPU, approximately 512 MiB of RAM, and `/var` backed by its persistent volume

#### Scenario: State survives restart and rebuild

- **WHEN** a proxy guest is restarted or its host is rebuilt with a new guest generation
- **THEN** its SSH host key, agenix identity, and certificate state under `/var` remain present

### Requirement: Floating VIP failover

The proxy guests SHALL run keepalived unicast VRRP on `eth0` between `.18` and `.19`, sharing VIP `192.168.10.16`. hp1 SHALL be preferred as master, VRRP traffic SHALL be allowed by the guest firewall, and a Caddy health check SHALL demote a master whose Caddy service is unhealthy.

#### Scenario: hp1 holds the VIP while both proxies are healthy

- **WHEN** both proxy guests are running and healthy
- **THEN** hp1 holds `192.168.10.16` as a secondary address and hp2 holds only `192.168.10.19`

#### Scenario: VIP moves after host loss

- **WHEN** hp1 becomes unavailable
- **THEN** hp2 adds `192.168.10.16` and clients addressing the VIP continue reaching the proxy after failover

#### Scenario: VIP moves after local proxy failure

- **WHEN** Caddy on the master proxy becomes unhealthy while the backup proxy is healthy
- **THEN** the health track demotes the master and the backup takes the VIP

#### Scenario: VRRP traffic is not blocked

- **WHEN** keepalived exchanges unicast VRRP advertisements between `.18` and `.19`
- **THEN** the guest firewall permits the VRRP protocol

### Requirement: Wildcard TLS via Route53 DNS-01

Each proxy guest SHALL serve HTTPS using a wildcard certificate for `*.app.d35c.net`, obtained and renewed through ACME DNS-01 with Route53. Issuance SHALL NOT require inbound public HTTP validation or a public A record, and each proxy SHALL be able to obtain and renew the certificate independently.

#### Scenario: Wildcard certificate secures the Jellyfin name

- **WHEN** a client connects to `https://jellyfin.app.d35c.net` through the VIP
- **THEN** the presented certificate is valid for `jellyfin.app.d35c.net` under `*.app.d35c.net`

#### Scenario: Issuance uses only outbound access and Route53

- **WHEN** a proxy guest starts with a valid Route53 credential and outbound HTTPS access
- **THEN** it completes DNS-01 validation and obtains the wildcard certificate without inbound WAN traffic

#### Scenario: Both proxies can serve the certificate

- **WHEN** either proxy guest holds the VIP
- **THEN** that proxy has a valid wildcard certificate available to serve

### Requirement: Route53 credential secret handling

The Route53 IAM credential SHALL be stored only as an agenix-encrypted secret in the repository and SHALL be decryptable by both proxy guests using their persistent SSH host keys. Cleartext credentials SHALL NOT enter the Nix store or repository, and the decrypted environment file SHALL be readable only by the proxy service context.

#### Scenario: Both proxies decrypt the secret at activation

- **WHEN** either proxy guest activates with its persistent SSH host key and the encrypted secret
- **THEN** the decrypted environment file is available to Caddy for Route53 authentication

#### Scenario: Cleartext is not stored in the repository or Nix store

- **WHEN** the repository and evaluated guest configuration are inspected
- **THEN** only ciphertext and secret references are present, not the IAM key values

### Requirement: Restricted IAM permissions

The Route53 IAM credential SHALL be restricted to the Route53 record operations needed for DNS-01 validation in the `d35c.net` hosted zone and SHALL NOT allow changes to unrelated hosted zones or other AWS services.

#### Scenario: Challenge records can be managed

- **WHEN** the credential is used to create or remove `_acme-challenge` records in the `d35c.net` hosted zone
- **THEN** Route53 accepts the change

#### Scenario: Unrelated changes are denied

- **WHEN** the credential is used to modify another hosted zone or call an unrelated AWS service
- **THEN** AWS denies the request

### Requirement: Request routing to configured upstreams

The proxies SHALL forward HTTPS requests for each `<name>.app.d35c.net` host that has an entry in the site's named upstream map to that entry's upstream, and SHALL NOT forward requests for unconfigured `*.app.d35c.net` names. Plain HTTP requests SHALL redirect to HTTPS.

#### Scenario: Jellyfin is reachable through the edge

- **WHEN** a LAN client requests `https://jellyfin.app.d35c.net`
- **THEN** the proxy forwards the request to `192.168.10.23:8096` and returns the Jellyfin interface

#### Scenario: FreshRSS is reachable through the edge

- **WHEN** a LAN client requests `https://freshrss.app.d35c.net`
- **THEN** the proxy forwards the request to `192.168.10.24:5000` and returns the FreshRSS interface

#### Scenario: Karakeep is reachable through the edge

- **WHEN** a LAN client requests `https://karakeep.app.d35c.net`
- **THEN** the proxy forwards the request to `192.168.10.22:3000` and returns the Karakeep interface

#### Scenario: A named upstream becomes a route without proxy code changes

- **WHEN** an entry is added to `site.app.upstreams`
- **THEN** the proxy configuration contains a host matcher for `<name>.app.d35c.net` and a `reverse_proxy` handler to that entry's endpoint without editing the proxy guest definition

#### Scenario: Unmatched subdomain is not forwarded

- **WHEN** a client requests `https://other.app.d35c.net`
- **THEN** the proxy does not forward the request and returns a 404 response

#### Scenario: HTTP redirects to HTTPS

- **WHEN** a client requests `http://jellyfin.app.d35c.net`, `http://freshrss.app.d35c.net`, or `http://karakeep.app.d35c.net`
- **THEN** the proxy redirects the request to HTTPS

### Requirement: Edge availability across host loss

The DNS and reverse-proxy edge SHALL remain available when either hp1 or hp2 is unavailable, provided the remaining host and the LAN are operational. Jellyfin availability when hp1 is down is outside this capability.

#### Scenario: hp1 loss keeps the edge available

- **WHEN** hp1 is unavailable and clients use the hp2 resolver
- **THEN** hp2 resolves app names and its proxy holds the VIP and serves the edge routes

#### Scenario: hp2 loss keeps the edge available

- **WHEN** hp2 is unavailable and clients use the hp1 resolver
- **THEN** hp1 resolves app names and its proxy holds the VIP and serves the edge routes
