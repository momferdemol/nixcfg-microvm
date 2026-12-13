# Tasks

## 1. Guest definition and site entry

- [x] 1.1 Create `guests/jellyfin/default.nix` importing `../../modules/guest`; set `microvm.hypervisor = "qemu"`, `vcpu = 4`, `mem = 4096`, a 64 GiB `/var` volume, and `system.stateVersion = "26.11"`; verify with `nix-instantiate --parse guests/jellyfin/default.nix`.
- [x] 1.2 Import `../../roles/fileshare.nix` and configure `roles.fileshare` to mount `site.shares.video` from `site.nas` at `/mnt/video`; verify the file parses and the mount uses the role's read-only, NFSv4.1, and automount policy.
- [x] 1.3 Add `services.jellyfin` with software transcoding (`threadCount = 4`, `encodingPreset = "veryfast"`, `throttleTranscoding = true`, `deleteSegments = true`, hardware acceleration off) and a guest-local `encoding.xml` install step; open only TCP 8096 beyond the guest baseline; verify the file parses and the evaluated config in 1.4 contains these values.
- [x] 1.4 Declare `hosts.hp1.guests.jellyfin` with MAC `02:00:00:00:11:01` (not used elsewhere) and the default tap; verify `nix build .#hp1-jellyfin-runner` succeeds and the evaluated guest config exposes the NFS mount, Jellyfin settings, 4 vCPU / 4 GiB / 64 GiB, and empty `microvm.devices`.
- [x] 1.5 Add `docs/feature/jellyfin-guest.md` and a README feature link; update `guests/README.md` and `docs/explainer/nfs-availability.md` so they no longer claim the inventory or the share has no consumer; verify the links resolve and `rg "currently starts empty|Why no consumer exists yet"` returns nothing.

## 2. Deployment and first boot

- [x] 2.1 Deploy hp1 with `nixos-rebuild switch --flake .#hp1`; verify `systemctl status microvm@jellyfin` is active and the guest console or SSH is reachable.
- [x] 2.2 Read the DHCP lease from the guest (`ip -br addr show eth0`, `ip route show default`, `cat /etc/resolv.conf`); verify `curl -I http://<lease-address>:8096` returns the Jellyfin web interface.
- [x] 2.3 Verify `/mnt/video` is mounted read-only and on demand: list the media, attempt `touch /mnt/video/.write-test` and expect failure, and confirm the mount options include `ro`, `nfsvers=4.1`, and automount.
- [x] 2.4 Complete Jellyfin first-run setup, add `/mnt/video` as a library, disable metadata and artwork writes into media folders, and verify the scan populates the library without changing the share.
- [x] 2.5 Force a transcode on a test file; verify it runs on the guest CPUs with the configured thread settings, and that no GPU device or passthrough is present.
- [x] 2.6 Check `/var` free space and the Jellyfin logs after the scan and transcode; verify metadata, cache, and transcode files are under `/var` and the media share is unchanged.
- [x] 2.7 Restart the guest or rebuild the host; verify Jellyfin configuration, library database, metadata, and the SSH host key persist from `/var`, and the service is reachable at the current lease.

## 3. Integration verification

- [x] 3.1 Confirm hp1 has no GPU, IOMMU, or VFIO configuration changes and the guest's `microvm.devices` is empty; verify with `git diff` and the evaluated guest config.
- [x] 3.2 Verify the NAS is not in the boot path: confirm `/mnt/video` is an automount with `nofail`; if a maintenance window is available, boot with the NAS unreachable and confirm Jellyfin starts and `/mnt/video` access fails without blocking boot.
- [x] 3.3 Run `openspec validate add-jellyfin-guest --strict` and verify the change validates.
