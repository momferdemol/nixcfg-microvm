# Design

## Context

hp1 is an HP ProDesk 600 G6 mini with an i5-10500T (6 cores / 12 threads, 35 W), 32 GB DDR4, a 1 TB NVMe SSD, and one 1 GbE port. The repository's guest inventory is empty. `roles/fileshare.nix` exists but has no consumer; `modules/guest` supplies the DHCP tap, key-only SSH, and serial console; the host supplies the bridge, runner, and site data. See `proposal.md` for motivation.

## Goals / Non-Goals

**Goals:**

- Add the first real guest and exercise the guest definition, runner, NFS mount, and persistent `/var` together.
- Run Jellyfin with software transcoding on the existing hardware, with no GPU or passthrough.
- Keep the media share read-only and all generated state on `/var`.
- Use DHCP for the guest identity and reach the service by its lease address.

**Non-Goals:**

- Hardware transcoding, GPU passthrough, VirGL video, or any host IOMMU/VFIO change.
- A static guest address, DNS record, `app.*` name, reverse proxy, or TLS.
- Automating Jellyfin's first-run admin or library configuration.
- Backup or restore of the `/var` volume.
- Running the guest on hp2; the definition remains host-agnostic, but this change declares it on hp1.

## Decisions

### Guest definition and site entry

Add `guests/jellyfin/default.nix`, importing `modules/guest` and `roles/fileshare.nix`, and declare `jellyfin` under `hosts.hp1.guests` with a unique MAC. The definition stays host-agnostic and uses the `site` special argument for the share. The alternative, a host-specific Jellyfin module, would break the existing guest contract. The alternative of configuring Jellyfin directly on hp1 would not validate the guest model.

### Direct NFS mount in the guest

The guest imports the fileshare role and mounts `site.nas:site.shares.video` at `/mnt/video` with the role's NFSv4.1, read-only, `noatime`, `nofail`, and automount policy. This reuses the existing capability and keeps the guest portable. Mounting the share on the host and exposing it through virtiofs was rejected: it couples the guest to hp1, requires a host path, and bypasses the role. An SMB client was rejected because the site already publishes NFS.

### Media identity mapping

The NAS read-only export maps every NFS client to its `media_reader` user and group with `Mapall`. NFSv4 `sec=sys` still matches credentials numerically, but the server replaces the client's asserted uid/gid with `media_reader`, so the guest does not need to match the export owner's numeric ID. The guest runs Jellyfin as its default service user, which keeps it independent of the NAS's `media_writer` UID and grants only the read access the export allows. Root squash remains in effect. Matching the export owner's uid/gid on the guest was rejected because it couples the guest to an internal NAS ID and runs the media server with the writer identity.

### Resource allocation

Use 4 vCPU, 4 GiB RAM, and a 64 GiB `/var` volume. Four vCPUs give software transcoding meaningful parallelism while leaving the 6-core host room for hp1's DNS service and other guests; vCPUs are not pinned, so idle capacity remains shareable. Four GiB covers Jellyfin and library scans. Sixty-four GiB gives metadata, artwork, and transcode scratch room on a 1 TB disk. A smaller 2 GiB/32 GiB guest would risk scan pressure and metadata growth; a 6 vCPU guest would consume more of the 35 W CPU budget without a clear throughput gain.

### Jellyfin configuration

Enable Jellyfin with hardware acceleration disabled, `threadCount = 4`, `encodingPreset = "veryfast"`, `throttleTranscoding = true`, and `deleteSegments = true`. The thread count matches the vCPUs, and the fast preset trades some quality for real-time software encoding. Jellyfin 12.4 has no concurrent-transcode setting, so the change does not impose a stream cap; the four-thread limit and the `veryfast` preset bound the load instead. The NixOS module only writes `encoding.xml` when hardware acceleration is enabled, so the guest installs the declarative encoding file in an `ExecStartPre` step. Tone mapping remains at the module default; HDR content is the expensive case and is not a target for this guest. The alternative of leaving the preset at `auto` was rejected because it makes performance less predictable.

### Firewall and access

Open TCP 8096 and keep the guest's baseline TCP 22. The NixOS Jellyfin module's `openFirewall` would also open 8920, 1900, and 7359; those are not needed for a LAN web UI. Jellyfin's HTTPS and DLNA can be added later as separate behaviour. Access is by the DHCP lease address; no host port forwarding is involved because the guest is on the site bridge.

### DHCP identity and external prerequisites

The site entry records only the MAC; the guest keeps the baseline DHCP configuration. No static address or DNS record is added, matching the site model and the user's decision. Because the lease can change, the NAS export should permit the site subnet rather than a single guest address. A DHCP reservation remains possible later without changing the repository, but it is not part of this change.

### State and media separation

Jellyfin's data directory, cache, metadata, artwork, and transcode scratch live under `/var`, which is the guest's persistent volume. The media mount stays read-only; the read-only mount is the enforcement point, so a misconfigured library option cannot write into the share. The alternative of a writable media share was rejected because the fileshare policy is read-only and the NAS owns the media.

### State version and documentation

Use `system.stateVersion = "26.11"`, the release current when the guest is created; hp1 remains at 26.05. Add `docs/feature/jellyfin-guest.md` and a README feature link so the new guest follows the repository's one-page-per-feature convention.

## Risks / Trade-offs

- **Software 4K/HDR transcoding may not keep real time** -> target 1080p SDR and use `veryfast`; revisit the VirGL video path if 4K/HDR becomes a requirement.
- **The 35 W CPU may throttle under sustained load** -> monitor during the transcode test; add a systemd CPU weight/quota if other guests are affected.
- **The NAS export may not allow the guest subnet** -> verify the export policy before deployment; the guest still boots and Jellyfin still starts when the NAS is unavailable.
- **DHCP lease changes move the URL** -> accepted; document that the address is read from the guest console or the router's lease table.
- **Read-only media prevents sidecar metadata** -> Jellyfin stores metadata under `/var`; keep library options from saving metadata or artwork into media folders. The read-only mount makes any such attempt fail rather than silently writing.
- **The first-run Jellyfin admin is unclaimed** -> the service is LAN-only; complete the setup promptly or restrict 8096 until it is done.
- **`/var` growth from metadata or transcodes** -> 64 GiB, throttling, segment deletion, and a post-deployment space check.
- **`forceEncodingConfig` overwrites UI encoding changes** -> intended; encoding settings are declarative. Library settings and users still live in the Jellyfin database on `/var`.
- **CPU contention with hp1's DNS role or later guests** -> 4 vCPUs, no pinning; if contention appears, use systemd CPU weight/quota.

## Migration Plan

1. Add the guest definition and site entry; build `.#hp1-jellyfin-runner`.
2. Deploy hp1 with the host configuration so `microvm.vms.jellyfin` and `microvm@jellyfin` are created.
3. On first boot, read the DHCP lease, verify `/mnt/video` is read-only, open `http://<lease-address>:8096`, create the admin, add `/mnt/video` as a library, keep metadata writes out of the media folders, and scan.
4. Run a transcode test and check CPU, `/var` free space, and the Jellyfin logs.
5. Roll back by removing the guest entry from the site plan and rebuilding, or by stopping `microvm@jellyfin`. The `/var` image remains under `/var/lib/microvms/jellyfin` and can be deleted manually; the NAS and hp1 are unaffected.
