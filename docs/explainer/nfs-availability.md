# NFS availability model

The fileshare role is built around one question: what should happen when the
NAS is unavailable? The answer is that nothing should block, fail, or delay a
host or guest boot.

## On-demand mounts

Every mount is an automount with an idle timeout. Nothing mounts at boot, so a
powered-off NAS cannot hold up boot or leave a failed systemd unit behind. The
first access mounts the export, and after an idle period the mount is released
and remounted on the next access.

The tradeoff is latency on the first access after an idle period. A busy share
stays mounted; an occasionally used share costs one mount delay per use. For a
small site this is a better default than making every consumer depend on the
NAS at boot.

## NFSv4 instead of NFSv3

NFSv4 uses a single service port and does not need rpcbind or `rpc.statd` on the
client. That removes auxiliary daemons and inbound firewall ports from every
consumer. It also removes mountd discovery, so an export cannot be listed
remotely with `showmount`; it has to be verified by mounting it.

The role therefore assumes the server speaks NFSv4. A v3-only server would need
a different client policy, including rpcbind and possibly statd.

## Read-only by policy

The shared policy is read-only and `noatime`. Read-only matches the intended
use: consumers read media or files, they do not write back to the NAS. `noatime`
avoids metadata writes on every read. A consumer can append options, but cannot
replace the policy, so one careless mount cannot make the share writable for
everyone.

## Why the policy is shared

The role exists so every consumer does not invent its own mount options. One
list of options means one availability model across hosts and guests, and a
change to the model happens in one file. Consumers still choose which export to
mount and where, because that is genuinely local: a media server and a
workstation want different shares at different paths.

## The first consumer

The role stays a capability: it does nothing until a consumer declares a mount.
The Jellyfin guest is the first consumer, mounting the `video` share read-only
at `/mnt/video`. That mount follows the same availability model, so Jellyfin
starts and boots without the NAS, and generated state is kept on the guest's
`/var` volume rather than written to the share.
