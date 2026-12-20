# FreshRSS guest

## What it provides

`nix/guests/freshrss/default.nix` is a host-agnostic guest definition declared
as `hosts.hp1.guests.freshrss` with MAC `02:00:00:00:11:03` and fixed address
`192.168.10.24`. The host generates `.#hp1-freshrss-runner` and a
`microvm@freshrss` service in the same way as for any other guest.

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

The site entry declares the fixed address `192.168.10.24`, so the baseline
guest module configures `eth0` statically with the site prefix length `/24`,
default route, and DNS servers from the site gateway; DHCP is disabled. Reach
the web interface directly at `http://192.168.10.24:5000`. The address stays
fixed across guest restarts and rebuilds without depending on a DHCP lease.
Port 80 is neither listened on nor opened in the guest.

The site edge publishes the guest as `https://freshrss.app.d35c.net` through
the [edge proxy](edge-proxy.md). The wildcard app DNS zone resolves all
`*.app.d35c.net` names to the VIP, and `site.app.upstreams.freshrss` is
`192.168.10.24:5000`, matching the guest's fixed address.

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
See [`docs/explainer/secrets.md`](../explainer/secrets.md) for the agenix
model and commands.

## Scope

The guest does not enable the FreshRSS API, does not fetch feeds from
private-network addresses, and keeps its credential only in the agenix secret
store. The guest entry declares the fixed `192.168.10.24` address, which must
remain outside the router's DHCP pool and unassigned to other devices; no
per-guest DNS record is added, and backup or restore of the `/var` volume is
out of scope.
