# Jellyfin media guest

## What it provides

`nix/guests/jellyfin/default.nix` is the first declared guest. It imports the guest
baseline and the fileshare role, and is declared as `hosts.hp1.guests.jellyfin`
with a fixed MAC and fixed address `192.168.10.23`. The host generates
`.#hp1-jellyfin-runner` and a `microvm@jellyfin` service in the same way as for
any other guest.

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

The site entry declares the fixed address `192.168.10.23`, so the baseline
guest module configures `eth0` statically with the site prefix length `/24`,
default route, and DNS servers from the site gateway; DHCP is disabled. Reach
the web interface directly at `http://192.168.10.23:8096`. The address stays
fixed across guest restarts and rebuilds without depending on a DHCP lease.
The site edge also publishes the guest as `https://jellyfin.app.d35c.net`
through the [edge proxy](edge-proxy.md), using the matching Jellyfin upstream
endpoint `192.168.10.23:8096` in `site.app.upstreams`.

Nothing mounts at boot. Jellyfin starts even when the NAS is offline, and the
first access to `/mnt/video` mounts the export. The mount is read-only, so a
misconfigured library option cannot write metadata or artwork back to the
share; generated state stays under `/var`. The `/var` volume survives guest
restarts and NixOS generation changes, keeping the configuration, library
database, metadata, and SSH host key.

## Scope

The guest uses software transcoding on the host CPUs: there is no GPU, PCI
passthrough, IOMMU, or VFIO configuration. The guest entry declares the fixed
`192.168.10.23` address, which must remain outside the router's DHCP pool and
unassigned to other devices; no per-guest DNS record is added, and the
matching upstream endpoint and `jellyfin.app.d35c.net` reverse proxy with TLS
live in the shared site edge configuration and proxy guest. Jellyfin's
first-run admin account and library setup are manual, and backup or restore of
the `/var` volume is out of scope.
