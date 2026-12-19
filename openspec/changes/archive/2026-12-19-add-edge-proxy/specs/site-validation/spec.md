# Spec Delta

## ADDED Requirements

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
