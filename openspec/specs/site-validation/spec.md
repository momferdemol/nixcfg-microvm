# site-validation Specification

## Purpose

Keeps the guest inventory in `sites/home.nix` internally consistent by rejecting invalid or colliding MAC addresses, tap names, and hostnames before NixOS or microVM evaluation.

## Requirements

### Requirement: Guest MAC validation

The site plan SHALL define a MAC for every guest. A guest MAC SHALL be six colon-separated hexadecimal octets and SHALL be unique across all hosts, because all guests share one L2 segment.

#### Scenario: Missing MAC is rejected

- **WHEN** a guest entry omits `mac`
- **THEN** evaluation fails with a message naming the host and guest

#### Scenario: Malformed MAC is rejected

- **WHEN** a guest MAC is not six colon-separated hexadecimal octets
- **THEN** evaluation fails with a message naming the host, guest, and MAC

#### Scenario: Duplicate MAC is rejected

- **WHEN** two guests anywhere in the site have the same MAC, compared case-insensitively
- **THEN** evaluation fails with a message naming the MAC and both host/guest entries

#### Scenario: Valid unique MACs are accepted

- **WHEN** every guest has a well-formed MAC and no two guests share one
- **THEN** evaluation proceeds

### Requirement: Guest tap validation

For every guest, the effective tap name, explicit or defaulted from the guest name, SHALL be 1 to 15 characters, contain only letters, digits, `_`, `-`, or `.`, be unique among guests on the same host, and SHALL NOT equal the site bridge or that host's uplink interface.

#### Scenario: Over-long tap is rejected

- **WHEN** an explicit tap, or the default `vm-<name>`, exceeds 15 characters
- **THEN** evaluation fails with a message naming the host, guest, and tap

#### Scenario: Invalid tap characters are rejected

- **WHEN** a tap is empty or contains characters other than letters, digits, `_`, `-`, or `.`
- **THEN** evaluation fails with a message naming the host, guest, and tap

#### Scenario: Duplicate tap on one host is rejected

- **WHEN** two guests on the same host resolve to the same effective tap
- **THEN** evaluation fails with a message naming the host, tap, and both guests

#### Scenario: Bridge or uplink collision is rejected

- **WHEN** a guest tap equals the site bridge or the host's uplink interface
- **THEN** evaluation fails with a message naming the host, guest, and colliding interface

#### Scenario: Same tap on different hosts is accepted

- **WHEN** the same tap name is used by guests on different hosts
- **THEN** evaluation proceeds, because each host has its own bridge

### Requirement: Guest name validation

Every guest name SHALL be a valid DNS hostname label: 1 to 63 characters, using only lowercase letters, digits, and hyphens, and starting and ending with an alphanumeric character.

#### Scenario: Invalid guest name is rejected

- **WHEN** a guest name is empty, longer than 63 characters, or contains uppercase letters, underscores, or other invalid characters
- **THEN** evaluation fails with a message naming the host and guest name

#### Scenario: Leading or trailing hyphen is rejected

- **WHEN** a guest name starts or ends with a hyphen
- **THEN** evaluation fails with a message naming the host and guest name

#### Scenario: Valid guest name is accepted

- **WHEN** every guest name is a valid hostname label
- **THEN** evaluation proceeds

### Requirement: Guest address validation

Guest entries MAY include an optional fixed IPv4 `address`. When present, it SHALL be a valid dotted-quad IPv4 address, unique across all guests, and SHALL NOT equal the site gateway, a host address, or the app VIP. Omitting `address` is valid and selects DHCP.

#### Scenario: Valid fixed guest address is accepted

- **WHEN** a guest entry provides a well-formed, unique `address` that does not collide with a site address
- **THEN** evaluation proceeds

#### Scenario: Malformed guest address is rejected

- **WHEN** a guest `address` is not a dotted-quad IPv4 address
- **THEN** evaluation fails with a message naming the host, guest, and address

#### Scenario: Duplicate guest address is rejected

- **WHEN** two guests anywhere in the site have the same fixed `address`
- **THEN** evaluation fails with a message naming the address and both host/guest entries

#### Scenario: Collision with a site address is rejected

- **WHEN** a fixed guest `address` equals the site gateway, a host address, or the app VIP
- **THEN** evaluation fails with a message naming the host, guest, and colliding address

#### Scenario: Omitted address remains a DHCP guest

- **WHEN** a guest entry omits `address`
- **THEN** validation passes and the guest remains a DHCP guest

### Requirement: Validation timing and reporting

Site validation SHALL run during flake evaluation before host configurations or runner packages are produced. A failure SHALL stop evaluation and report every detected problem with the affected host, guest, and offending value.

#### Scenario: Invalid plan blocks build outputs

- **WHEN** the site plan contains any validation error
- **THEN** evaluating host configurations or runner packages fails before they are built

#### Scenario: Multiple errors are reported together

- **WHEN** the site plan contains several validation errors
- **THEN** the failure message lists each error rather than stopping at the first one

#### Scenario: Valid plan proceeds

- **WHEN** the site plan passes every validation rule
- **THEN** host configurations and runner packages evaluate normally
