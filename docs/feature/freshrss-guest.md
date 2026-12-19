# FreshRSS guest

## What it provides

`nix/guests/freshrss/default.nix` is a host-agnostic guest definition declared
as `hosts.hp1.guests.freshrss` with MAC `02:00:00:00:11:03` and no fixed
address. The host generates `.#hp1-freshrss-runner` and a `microvm@freshrss`
service in the same way as for any other guest.

The guest definition sets:

- the QEMU hypervisor with 1 vCPU and 1024 MiB of RAM;
- an 8 GiB `/var` volume for FreshRSS configuration, its SQLite database, and
  the SSH host key;
- `system.stateVersion = "26.11"`;
- FreshRSS with SQLite storage, form authentication for the default `freshrss`
  user, and `baseUrl` set to `https://freshrss.app.d35c.net`;
- the FreshRSS API disabled and no private-network feed allowlist;
- nginx listening only on TCP 5000, keeping port 80 free for a later service;
- TCP 5000 in the guest firewall, in addition to the baseline's TCP 22.

The FreshRSS password is stored only in the agenix-encrypted secret
`nix/secrets/freshrss-password.age`, encrypted to the administrative key and
the guest's persistent SSH host key. The guest decrypts it at activation to
`/run/agenix/freshrss-password` with mode `0400`, owned by the `freshrss`
service user (the config service reads it as that user). No cleartext password
is kept in the guest definition or Nix store. FreshRSS requires passwords to be
at least 7 characters long, so the supplied 22-character credential is used
instead of a short `admin` password.

## Behaviour

The guest keeps the baseline DHCP interface, so its address, default route,
and DNS servers come from the LAN lease; the site entry records only the MAC.
Reach the web interface directly at `http://<lease-address>:5000`, finding the
address on the guest console or in the DHCP lease table. Port 80 is neither
listened on nor opened in the guest.

The site edge publishes the guest as `https://freshrss.app.d35c.net` through
the [edge proxy](edge-proxy.md). The wildcard app DNS zone already resolves
all `*.app.d35c.net` names to the VIP; only the `site.app.upstreams.freshrss`
entry changes after deployment.

## Secret bootstrap and rotation

The guest generates its SSH host key on first boot on the persistent `/var`
volume. A fresh deployment therefore bootstraps the secret in two steps:

1. Boot the guest once without the secret wiring (or with the baseline guest
   only) and collect `/var/lib/ssh/ssh_host_ed25519_key.pub`.
2. Add that public key to `nix/secrets/agenix-rules.nix`, encrypt the password
   into `nix/secrets/freshrss-password.age`, and enable the full FreshRSS
   service with the secret wiring.

To rotate the password, overwrite the encrypted secret from `nix/secrets/` with
the new value and redeploy `hp1`. If the guest `/var` volume is replaced, its
host key changes: collect the new public key, update the recipient in
`agenix-rules.nix`, re-encrypt the secret, and redeploy. The FreshRSS config
service recreates the default account and configuration from the new secret.
See [`nix/secrets/README.md`](../../nix/secrets/README.md) for the agenix
commands.

## Two-stage DHCP rollout

Because the guest uses DHCP, the edge upstream cannot be filled in until the
first boot reveals the lease address:

1. Deploy `hp1` with the guest definition and the MAC-only site entry, without
   `site.app.upstreams.freshrss`. Verify `microvm@freshrss` is active, the
   guest has a DHCP lease, FreshRSS listens on TCP 5000, and TCP 80 is not
   served. Check the UI through the edge only after the next step, since
   `baseUrl` already points at the edge name.
2. Reserve the learned lease address for MAC `02:00:00:00:11:03` on the
   router, add `site.app.upstreams.freshrss = "<lease-ip>:5000"` to
   `nix/sites/home.nix`, and redeploy both `hp1` and `hp2` so both proxies
   serve the new route.

Reserving the lease address is what keeps the edge route stable across guest
restarts.

## Scope

The guest does not enable the FreshRSS API, does not fetch feeds from
private-network addresses, and keeps its credential only in the agenix secret
store. The guest entry has no static address or DNS record; backup or restore
of the `/var` volume is out of scope.
