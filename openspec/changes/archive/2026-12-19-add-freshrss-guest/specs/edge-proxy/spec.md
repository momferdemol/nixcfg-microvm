# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: Request routing to Jellyfin`
- TO: `### Requirement: Request routing to configured upstreams`

## MODIFIED Requirements

### Requirement: Shared app edge definition

The site plan SHALL define the app edge with domain `app.d35c.net`, VIP `192.168.10.16`, fixed out-of-DHCP-scope proxy management addresses `192.168.10.18` for hp1 and `192.168.10.19` for hp2, and a named upstream map containing the Jellyfin endpoint `192.168.10.23:8096` and a FreshRSS endpoint targeting the guest on TCP 5000. Host DNS and proxy configuration SHALL derive from this shared definition.

#### Scenario: Site consumers use one definition

- **WHEN** the site configuration is evaluated
- **THEN** hp1 and hp2 DNS records, both proxy guests, the Jellyfin route, and the FreshRSS route reference the same domain, VIP, management addresses, and upstream map

#### Scenario: Jellyfin upstream is defined in the site plan

- **WHEN** the edge's Jellyfin upstream is read
- **THEN** it is `192.168.10.23:8096`

#### Scenario: FreshRSS upstream is defined in the site plan

- **WHEN** the edge's FreshRSS upstream is read
- **THEN** it targets the FreshRSS guest on TCP 5000

### Requirement: Request routing to configured upstreams

The proxies SHALL forward HTTPS requests for each `<name>.app.d35c.net` host that has an entry in the site's named upstream map to that entry's upstream, and SHALL NOT forward requests for unconfigured `*.app.d35c.net` names. Plain HTTP requests SHALL redirect to HTTPS.

#### Scenario: Jellyfin is reachable through the edge

- **WHEN** a LAN client requests `https://jellyfin.app.d35c.net`
- **THEN** the proxy forwards the request to `192.168.10.23:8096` and returns the Jellyfin interface

#### Scenario: FreshRSS is reachable through the edge

- **WHEN** a LAN client requests `https://freshrss.app.d35c.net`
- **THEN** the proxy forwards the request to the FreshRSS upstream on TCP 5000 and returns the FreshRSS interface

#### Scenario: A named upstream becomes a route without proxy code changes

- **WHEN** an entry is added to `site.app.upstreams`
- **THEN** the proxy configuration contains a host matcher for `<name>.app.d35c.net` and a `reverse_proxy` handler to that entry's endpoint without editing the proxy guest definition

#### Scenario: Unmatched subdomain is not forwarded

- **WHEN** a client requests `https://other.app.d35c.net`
- **THEN** the proxy does not forward the request and returns a 404 response

#### Scenario: HTTP redirects to HTTPS

- **WHEN** a client requests `http://jellyfin.app.d35c.net` or `http://freshrss.app.d35c.net`
- **THEN** the proxy redirects the request to HTTPS
