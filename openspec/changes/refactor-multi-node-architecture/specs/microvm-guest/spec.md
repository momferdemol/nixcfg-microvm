# Spec Delta

## ADDED Requirements

### Requirement: Host-independent guest definition
A guest definition SHALL be instantiable on any site node by supplying only the site plan, the guest's site entry, and a tap name; it SHALL NOT import a node-specific file or reference the site bridge or node address.

#### Scenario: Same guest on two nodes
- **WHEN** the same guest definition is instantiated under hp600 and hp601 with different site entries
- **THEN** each evaluation produces a guest with that node's assigned address and MAC and neither evaluation references the other node

#### Scenario: Guest does not know the bridge
- **WHEN** a guest evaluation is inspected
- **THEN** the guest declares its tap but contains no `br0` reference; the host attaches the tap to the site bridge

## MODIFIED Requirements

### Requirement: Declared guest resources
Each declared guest SHALL boot with the vCPU and memory declared in its guest envelope.

#### Scenario: Guest reports declared resources
- **WHEN** a root shell in a declared guest runs `nproc` and `free -m`
- **THEN** it reports the configured vCPU count and approximately the configured memory

### Requirement: LAN network membership
Each guest SHALL configure `eth0` with its site-assigned static address and prefix, use the site gateway, keep DHCP disabled, and have outbound TCP connectivity through the LAN.

#### Scenario: Guest receives its static address
- **WHEN** a guest finishes booting
- **THEN** `eth0` has its site-assigned address and prefix and the default route points at `192.168.10.1`

#### Scenario: Guest reaches the internet
- **WHEN** a root shell in the guest opens a TCP connection to a public endpoint
- **THEN** the connection succeeds through the LAN gateway

#### Scenario: Address does not depend on DHCP
- **WHEN** the guest has been up longer than a DHCP lease would take
- **THEN** `eth0` still carries its site-assigned address

### Requirement: Direct LAN SSH
Each guest SHALL run sshd, SHALL accept only public-key authentication for root, and SHALL be reachable at its site-assigned address on port 22 from the host and other machines on `192.168.10.0/24`.

#### Scenario: Key-based login over the LAN
- **WHEN** an operator runs `ssh root@<guest-address>` from the host or another LAN machine with the authorized key
- **THEN** the guest grants a root shell

#### Scenario: Password authentication is refused
- **WHEN** a client attempts SSH password authentication against the guest's site address on port 22
- **THEN** the guest refuses the method

### Requirement: Portable guest runner
The flake SHALL expose a buildable runner package named `<node>-<guest>-runner` for each declared guest, and the guest definition SHALL depend only on the site plan, the guest's identity, and the host-provided tap name, not on a node-specific file or the bridge name.

#### Scenario: Build and boot off-host
- **WHEN** `nix build .#<node>-<guest>-runner` is run on another x86_64 Linux machine with KVM, the site bridge exists, and `tap-up` is run before `microvm-run`
- **THEN** the guest boots with that node's site data and address

#### Scenario: Same guest definition on another node
- **WHEN** the same guest is declared under hp601 with its own site entry and hp601's hardware file is present
- **THEN** `.#hp601-<guest>-runner` builds with hp601's address and MAC

## REMOVED Requirements

### Requirement: Unbound DNS service
**Reason**: DNS moves from a guest to the node-local `dns` role on the site node; guests are generic envelopes and no longer own the resolver.
**Migration**: Enable `roles/dns.nix` on the node and query the node's site address; a future guest that needs a resolver can import the same role.

### Requirement: Local DNS redirect
**Reason**: The local `app.d35c.net` zone moves to the node-local `dns` role.
**Migration**: Enable `roles/dns.nix` on the node; the role answers `app.d35c.net` with the site's app address.
