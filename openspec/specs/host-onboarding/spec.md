# host-onboarding Specification

## Purpose

Defines how physical hosts are declared in the site plan, exposed as buildable flake outputs, and composed from the shared host baseline with node-specific hardware and opt-in roles.

## Requirements

### Requirement: Declarative site host entry

Every physical host SHALL be declared in the site plan with a unique static IPv4 address outside the router DHCP pool, an uplink interface matching the host operating system, and a `guests` attribute that may be empty.

#### Scenario: Host networking facts are declared

- **WHEN** the site plan is evaluated for `tuf`
- **THEN** its entry provides static address `192.168.10.13`, uplink `enp4s0`, and a guest inventory declaring `forgejo`

#### Scenario: Empty guest inventory is accepted

- **WHEN** a declared host has an empty `guests` set
- **THEN** site evaluation proceeds without creating guest runners for that host

### Requirement: Per-host flake outputs

The flake SHALL expose a `nixosConfigurations.<node>` entry and an `x86_64-linux` host package for every declared host, and SHALL produce runner packages only for declared guests.

#### Scenario: Host outputs exist

- **WHEN** the flake outputs are evaluated
- **THEN** `nixosConfigurations.tuf` and `packages.x86_64-linux.tuf` exist alongside the existing host outputs

#### Scenario: Declared guest produces a runner

- **WHEN** `tuf` declares the `forgejo` guest
- **THEN** the flake produces `.#tuf-forgejo-runner`

#### Scenario: Host without guests has no runners

- **WHEN** a declared host has an empty guest inventory
- **THEN** the flake produces no `<node>-<guest>-runner` package for that host

### Requirement: Host baseline composition

Each host configuration SHALL import the shared host baseline and its node-local hardware configuration, set `system.stateVersion` to its initial NixOS release, and add only node-specific hardware and explicitly selected roles.

#### Scenario: Host uses the shared baseline

- **WHEN** the `tuf` configuration is evaluated
- **THEN** it imports the shared host modules and hardware file, reports hostname `tuf`, and sets `system.stateVersion` to `26.05`

#### Scenario: Host selects no roles

- **WHEN** `tuf` is evaluated
- **THEN** it does not enable the dual-host app DNS role or any other current role

### Requirement: Static host bridge addressing

A declared host SHALL place its static site address on the site bridge and attach its uplink interface to that bridge as a member with no address of its own and DHCP disabled.

#### Scenario: Host address is configured on the bridge

- **WHEN** the network configuration for `tuf` is evaluated
- **THEN** `br0` carries `192.168.10.13/24` with gateway `192.168.10.1`, and `enp4s0` is a DHCP-disabled bridge member

### Requirement: CPU microcode adaptation

The host baseline SHALL enable redistributable firmware so that the microcode update setting generated for either an Intel or an AMD host is active.

#### Scenario: AMD microcode setting is active

- **WHEN** `tuf` evaluates with the AMD microcode setting in its hardware file
- **THEN** redistributable firmware is enabled and the AMD microcode update setting resolves to enabled

#### Scenario: Existing Intel hosts remain supported

- **WHEN** `hp1` or `hp2` evaluates with its Intel microcode setting
- **THEN** redistributable firmware remains enabled and the Intel microcode update setting resolves to enabled
