# site-resolver Specification

## Purpose

Defines explicit site resolver addressing for hosts so dev names resolve reliably while preserving hp1/hp2 resolver redundancy and guest DNS behavior.

## Requirements

### Requirement: Explicit site resolver list

The site plan SHALL declare the resolver addresses for the site's two DNS hosts as a single explicit list, and host network configuration SHALL derive host resolver settings from that list instead of hard-coding the gateway. The declared resolver addresses SHALL match the hp1 and hp2 site addresses.

#### Scenario: Site plan exposes the resolver addresses

- **WHEN** the site plan is evaluated
- **THEN** its resolver list contains `192.168.10.11` and `192.168.10.12`

#### Scenario: Host network configuration derives from the list

- **WHEN** any host's network configuration is evaluated
- **THEN** its resolver settings come from the site resolver list rather than a hard-coded gateway address

### Requirement: Local-first host resolvers on hp1 and hp2

hp1 and hp2 SHALL use their own local unbound resolver first and the peer host resolver second: hp1 SHALL resolve through `127.0.0.1` then hp2, and hp2 through `127.0.0.1` then hp1. The host resolver lists SHALL be explicit and SHALL NOT depend on implicit unbound prepending or duplicate the loopback entry.

#### Scenario: hp1 resolver order

- **WHEN** the hp1 host resolver configuration is evaluated
- **THEN** its nameservers are `127.0.0.1` followed by hp2's site address

#### Scenario: hp2 resolver order

- **WHEN** the hp2 host resolver configuration is evaluated
- **THEN** its nameservers are `127.0.0.1` followed by hp1's site address

#### Scenario: Local unbound failure falls back to the peer

- **WHEN** hp1's local unbound service is unavailable
- **THEN** hp1 attempts the peer resolver next rather than depending on the gateway for dev names

### Requirement: Independent unbound forwarding

The unbound instances on hp1 and hp2 SHALL continue forwarding public queries directly to their configured public forwarders and SHALL NOT depend on the other host's system resolver. Changing host resolver lists SHALL NOT create a recursive dependency between the two unbound instances.

#### Scenario: Unbound forwarding remains independent

- **WHEN** the hp1 or hp2 unbound configuration is evaluated
- **THEN** its root forward zone points to the configured public forwarders, not the peer host's system resolver

#### Scenario: Existing local zones remain served

- **WHEN** a client queries either hp1 or hp2 unbound for an app or dev name
- **THEN** the local zones and records are still served directly by that unbound instance

### Requirement: Tuf uses both node resolvers without running DNS

`tuf` SHALL configure both hp1 and hp2 resolver addresses in order as its host resolvers, SHALL NOT enable a DNS role or resolver service, and SHALL resolve `dev.d35c.net` names through hp1 or hp2. If the first resolver is unavailable, tuf SHALL fall back to the second.

#### Scenario: Tuf resolver list

- **WHEN** the tuf host resolver configuration is evaluated
- **THEN** its nameservers are hp1's address followed by hp2's address

#### Scenario: Tuf still runs no resolver

- **WHEN** the tuf host configuration is evaluated
- **THEN** unbound and the DNS role are not enabled on tuf

#### Scenario: Tuf resolves a dev name through site resolvers

- **WHEN** a Nix operation on tuf resolves `harmonia.dev.d35c.net`
- **THEN** the name resolves to `192.168.10.26` using hp1 or hp2

### Requirement: Guests retain gateway DNS

Fixed-address guests SHALL continue using the site gateway as their DNS server, and DHCP guests SHALL continue receiving DNS from the DHCP lease. Host resolver changes SHALL NOT alter guest DNS configuration.

#### Scenario: Fixed-address guest keeps gateway DNS

- **WHEN** a fixed-address guest is evaluated
- **THEN** its configured nameserver is the site gateway, not the hp1/hp2 resolver list

#### Scenario: DHCP guest keeps lease DNS

- **WHEN** a DHCP guest boots
- **THEN** it obtains its DNS servers from the DHCP lease as before
