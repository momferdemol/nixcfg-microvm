# Proposal

## Why

The repository defines a complete guest model, a read-only NFS fileshare role, and an empty guest inventory, but no real guest has exercised them yet. Jellyfin is the first workload: it needs persistent state, a read-only media source, and a LAN-facing service. Running it as a microVM on hp1 validates the guest contract end to end without GPU passthrough; software transcoding keeps the guest self-contained on hp1's 6-core i5-10500T.

## What Changes

- Add a host-agnostic `guests/jellyfin/default.nix` that imports the guest baseline and the fileshare role.
- Declare `jellyfin` under `hosts.hp1.guests` with a unique MAC. The guest obtains its address, default route, and DNS from DHCP; no static guest address or DNS record is added.
- Mount `site.shares.video` from `site.nas` at `/mnt/video` read-only and on demand, reusing `roles/fileshare.nix`.
- Allocate 4 vCPU, 4 GiB RAM, and a 64 GiB persistent `/var` volume; set the guest's initial state version to `26.11`.
- Enable Jellyfin with software transcoding: four transcode threads, the `veryfast` preset, throttling, segment deletion, and declarative encoding configuration.
- Open TCP 8096 in the guest firewall only.
- Produce the `.#hp1-jellyfin-runner` package through the existing runner generation.
- Document the guest as a feature and link it from the README.
- Make no host-side changes: no GPU, no PCI passthrough, and no DNS changes.

## Capabilities

### New Capabilities

- `jellyfin-guest`: the Jellyfin guest definition, its read-only media mount, service configuration, resource allocation, persistent state, and reachability through its DHCP lease.

### Modified Capabilities

None. No existing capability has a spec-level requirement change.

## Impact

- New `guests/jellyfin/default.nix`.
- `sites/home.nix` gains the hp1 guest entry.
- New flake package `.#hp1-jellyfin-runner` and host entry `microvm.vms.jellyfin`.
- No changes to `hosts/hp1`, `modules/host`, `modules/guest`, or `roles/fileshare`.
- External prerequisites: the NAS export must permit the site subnet, and Jellyfin's first-run setup and library configuration remain manual.
- Documentation: add `docs/feature/jellyfin-guest.md` and a README feature link.
