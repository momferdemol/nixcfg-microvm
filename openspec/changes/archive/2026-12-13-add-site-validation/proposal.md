# Proposal

## Why

The site plan in `sites/home.nix` is the source of truth for guest identity. Today a malformed or duplicate MAC, a duplicate or over-long tap name, or an invalid guest hostname is only discovered when a guest fails to boot or a tap cannot be created. As the guest inventory grows, the chance of these mistakes grows with it, and the failures are harder to diagnose after deployment. Validating the plan during flake evaluation makes the mistake fail immediately, before any host or runner is built.

## What Changes

- Add a reusable site validation function that scans every guest in `site.hosts`.
- Reject missing, malformed, or duplicate guest MACs across the whole site.
- Reject guest taps that are not safe Linux interface names, exceed 15 characters, duplicate another tap on the same host, or collide with the site bridge or that host's uplink. Validate the effective tap, including the default `vm-<name>`.
- Reject guest names that are not valid DNS hostname labels, since the name becomes `networking.hostName` and the default tap.
- Wire validation into flake evaluation so host configurations and runner packages fail early with a message naming the host, guest, and offending value.
- Document the enforced rules in `guests/README.md` and add a feature page.

Out of scope: resource budgets, deriving `hostDefs` from the site plan, DHCP reservations, backups, monitoring, secrets, and any runtime guest or host behavior change.

## Capabilities

### New Capabilities

- `site-validation`: evaluation-time validation of the site plan's guest identity, including MAC addresses, tap names, and guest hostnames.

### Modified Capabilities

None. No existing capability's requirements change.

## Impact

- New validation logic under `lib/`.
- `flake.nix` evaluates the site through the validation function before producing `nixosConfigurations` or runner packages.
- `docs/feature/site-validation.md` and a README feature link; `guests/README.md` documents the enforced rules.
- No changes to `sites/home.nix` contents, host modules, guest modules, or runtime networking.
