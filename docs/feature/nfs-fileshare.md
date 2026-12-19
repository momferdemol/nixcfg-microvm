# On-demand NFS fileshare mounts

## What it provides

`nix/roles/fileshare.nix` declares read-only NFS mounts with one shared
availability policy. Each mount entry supplies a `server`, an `export`, a
`mountPoint`, and optional `extraOptions`.

The role emits one `fileSystems` entry per mount with:

- NFSv4.1,
- read-only and `noatime`,
- `nofail` and `_netdev`,
- an on-demand automount with a 300-second idle timeout and a 15-second mount
  timeout.

`extraOptions` is appended to the policy, so a consumer can add options but
cannot replace the shared ones.

## Behaviour

Nothing mounts at boot. A powered-off server does not delay boot or leave a
failed unit; the first access mounts the export, and a later access remounts it
after an idle release. Because the role is host-agnostic, a host and a guest
can import the same file, and the site plan supplies the server and export
names.

NFSv4 avoids rpcbind, `rpc.statd`, and inbound firewall ports on the consumer.
It also has no mountd discovery, so an export is verified by mounting it rather
than by listing it with `showmount`.

## Scope

The role only mounts existing exports; it does not serve NFS. Consumers opt in
per mount. A share that no consumer enables has no effect.
