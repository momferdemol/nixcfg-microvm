# Jellyfin media guest

## What it provides

`nix/guests/jellyfin/default.nix` is the first declared guest. It imports the guest
baseline and the fileshare role, and is declared as `hosts.hp1.guests.jellyfin`
with a fixed MAC. The host generates `.#hp1-jellyfin-runner` and a
`microvm@jellyfin` service in the same way as for any other guest.

The guest definition sets:

- the QEMU hypervisor with 4 vCPUs and 4 GiB of RAM;
- a 64 GiB `/var` volume for Jellyfin state, cache, metadata, and transcode
  scratch;
- `system.stateVersion = "26.11"`;
- a read-only, on-demand NFSv4.1 mount of `site.shares.video` from `site.nas`
  at `/mnt/video`, using the fileshare role's shared policy;
- Jellyfin with hardware acceleration disabled, four transcode threads, the
  `veryfast` preset, transcode throttling, segment deletion, and declarative
  encoding configuration;
- TCP 8096 in the guest firewall, in addition to the baseline's TCP 22.

## Behaviour

The NAS read-only export maps every NFS client to its `media_reader` identity
with `Mapall`, so the guest runs Jellyfin as its default service user and does
not need a site-specific uid/gid. Root squash stays in effect; media access
does not depend on root.

The NixOS Jellyfin module only writes `encoding.xml` when hardware acceleration
is enabled, so the guest installs its declarative encoding file in an
`ExecStartPre` step. Jellyfin 12.4 has no concurrent-transcode setting; the
four-thread limit and the `veryfast` preset bound the software-transcode load.

The guest keeps the baseline DHCP interface, so its address, default route,
and DNS servers come from the LAN lease; the site entry records only the MAC.
Reach the web interface directly at `http://<lease-address>:8096`, finding the
address on the guest console or in the DHCP lease table. A new lease needs no
repository or DNS change. The site edge also publishes the guest as
`https://jellyfin.app.d35c.net` through the [edge proxy](edge-proxy.md), using
the reserved Jellyfin upstream endpoint in the site edge definition.

Nothing mounts at boot. Jellyfin starts even when the NAS is offline, and the
first access to `/mnt/video` mounts the export. The mount is read-only, so a
misconfigured library option cannot write metadata or artwork back to the
share; generated state stays under `/var`. The `/var` volume survives guest
restarts and NixOS generation changes, keeping the configuration, library
database, metadata, and SSH host key.

## Scope

The guest uses software transcoding on the host CPUs: there is no GPU, PCI
passthrough, IOMMU, or VFIO configuration. The guest entry has no static
address or DNS record; its stable upstream endpoint and `jellyfin.app.d35c.net`
reverse proxy with TLS live in the shared site edge configuration and proxy
guest. Jellyfin's first-run admin account and library setup are manual, and
backup or restore of the `/var` volume is out of scope.
