# Harmonia guest

## What it provides

`nix/guests/harmonia/default.nix` is a host-agnostic guest definition declared
as `hosts.tuf.guests.harmonia` with MAC `02:00:00:00:13:02` and fixed address
`192.168.10.26` (taken from `site.dev.services.harmonia.address`). The tuf host
generates `.#tuf-harmonia-runner` and a `microvm@harmonia` service in the same
way as for any other guest.

The guest definition sets:

- the QEMU hypervisor with 2 vCPUs and 1024 MiB RAM;
- a 4 GiB `/var` volume for the SSH host key and Caddy certificate state;
- `system.stateVersion = "26.11"`;
- read-only virtiofs shares of `tuf`'s host `/nix/store` at `/nix/store` and
  `/nix/var/nix/db` at `/run/host-nix-db`; sharing `/nix/store` sets
  `microvm.storeOnDisk = false`, so no guest-local store disk is built;
- `services.harmonia.cache` bound to loopback `127.0.0.1:5000` (the mapped
  `site.dev.services.harmonia.port`), reading metadata from
  `/run/host-nix-db/db.sqlite` and signing keys from
  `/run/agenix/harmonia-signing-key`;
- guest-local Caddy built with `nix/lib/caddy-route53.nix`, serving only the
  exact name `harmonia.dev.d35c.net` with `tls { dns route53 }` (propagation
  delay 15s and resolvers 1.1.1.1 and 8.8.8.8), redirecting
  `http://harmonia.dev.d35c.net` to HTTPS, and reverse-proxying to
  `127.0.0.1:5000`;
- TCP 80 and 443 in the guest firewall for Caddy in addition to the baseline's
  TCP 22; TCP 5000 stays bound to loopback and is not opened.

The `site.dev` map owns the service address and port; the guest takes its fixed
address from the site entry and its cache port from
`site.dev.services.harmonia.port`. The retired placeholder `192.168.10.17`
remains unused.

## Behaviour and store sharing

The site entry declares the fixed address `192.168.10.26`, so the baseline
guest module configures `eth0` statically with the site prefix length `/24`,
default route, and DNS servers from the site gateway; DHCP is disabled. The
harmonia listener is bound to loopback; LAN clients reach the cache through
Caddy on `https://harmonia.dev.d35c.net`. The local dev zone on hp1 and hp2
resolves `harmonia.dev.d35c.net` directly to `192.168.10.26`, and tuf resolves
it through the explicit `192.168.10.11` / `192.168.10.12` resolver list.

The host `/nix/store` and `/nix/var/nix/db` are exposed to the guest with
`proto = "virtiofs"` and `readOnly = true`. Packages copied into `tuf`'s host
store therefore become serveable immediately without rebuilding or redeploying
the guest, while writes or deletes through the shared mount fail and leave the
host store unchanged. The separate host Nix database path lets Harmonia read
SQLite metadata for the host store directly; the guest's own
`/nix/var/nix/db` remains local for boot-time closure registration.

## Guest-local HTTPS and certificate

Caddy uses the same Route53-enabled build helper (`nix/lib/caddy-route53.nix`)
as the proxy and Forgejo guests. It obtains and renews an ACME certificate for
the exact name `harmonia.dev.d35c.net` only (no `*.dev.d35c.net` wildcard)
through Route53 DNS-01, redirects HTTP with a 308, and reverse-proxies to
`127.0.0.1:5000`. Certificate issuance needs only outbound HTTPS and Route53
access, not a public A record or inbound WAN traffic.

The credential reuses the existing agenix secret
`nix/secrets/route53.env.age` shared with the proxy guests and Forgejo. The
guest declares `age.secrets."route53.env"` with identity
`/var/lib/ssh/ssh_host_ed25519_key` on the persistent `/var` volume, mode
`0400`, owner root, and sets `services.caddy.environmentFile` to the decrypted
`/run/agenix/route53.env`. The IAM user is restricted as described in
[`docs/feature/edge-proxy.md`](../feature/edge-proxy.md) to
`_acme-challenge.*` TXT changes in the `d35c.net` hosted zone.

## Signing key

The cache signs narinfo responses with a dedicated binary-cache keypair named
`harmonia.dev.d35c.net-1`, generated offline with
`nix-store --generate-binary-cache-key`. The private key is stored only as
agenix ciphertext in `nix/secrets/harmonia-signing-key.age`, decryptable by the
administrative keys and the Harmonia guest's persistent SSH host key, with mode
`0400` owned by root. The guest declares
`age.secrets."harmonia-signing-key"` and wires its decrypted path into
`services.harmonia.cache.signKeyPaths`; the NixOS module passes it to the
service as a systemd credential. Only the public half is committed, in the site
cache definition, and used by hosts as a trusted public key. No cleartext key
material appears in tracked files or the Nix store.

## Secret bootstrap and rotation

The guest's SSH host key is created on first boot, so a fresh deployment uses
the two-stage bootstrap from
[`docs/explainer/secrets.md`](../explainer/secrets.md). The guest consumes two
secrets, `route53.env` and `harmonia-signing-key`:

1. Deploy a bootstrap revision of `tuf` with the guest present but without the
   secret/Caddy/Harmonia wiring (or with those services disabled), so the guest
   boots and creates `/var/lib/ssh/ssh_host_ed25519_key`.
2. Collect `/var/lib/ssh/ssh_host_ed25519_key.pub` from the guest and add that
   public key to the `route53.env.age` entry in `nix/secrets/agenix-rules.nix`
   and to the `harmonia-signing-key.age` entry alongside the administrative
   keys, both proxy guest keys, and the Forgejo guest key.
3. From `nix/secrets/`, rekey `route53.env.age` so the Harmonia recipient is
   included, and create/rekey `harmonia-signing-key.age` containing the private
   binary-cache key:

   ```bash
   cd nix/secrets
   nix run github:ryantm/agenix -- -r -i ~/.ssh/id_ed25519
   printf '%s\n' '<private-binary-cache-key>' |
     nix run github:ryantm/agenix -- -e harmonia-signing-key.age -i ~/.ssh/id_ed25519
   ```

4. Restore the full agenix, Caddy, and Harmonia wiring in
   `nix/guests/harmonia/default.nix`, redeploy `tuf` (and the proxy hosts if
   `route53.env.age` changed), and verify `/run/agenix/route53.env` and
   `/run/agenix/harmonia-signing-key` exist with mode `0400` owned by root and
   that Caddy obtains the certificate for `harmonia.dev.d35c.net`.

To rotate a secret, re-encrypt the affected `.age` file with the new value,
redeploy all consumers, verify them, and retire the old credential. After any
recipient change, rekey from `nix/secrets/` with
`nix run github:ryantm/agenix -- -r -i ~/.ssh/id_ed25519` and redeploy all
consumers. If the guest `/var` volume is lost, replace its old recipient key in
`nix/secrets/agenix-rules.nix`, rekey both secrets, and redeploy `tuf` and the
proxy hosts.

## Upload workflow

`tuf` sets `nix.settings.trusted-users = [ "root" "operator" ]`, and no other
host adds `operator`. From a workstation with the administrative `operator` SSH
key, copy a closure to `tuf`'s store without root SSH:

```bash
nix copy --to ssh-ng://operator@tuf /run/current-system
```

Replace `/run/current-system` with the installable or store path you want to
cache. Once the path is in `tuf`'s host store, Harmonia serves its narinfo and
NAR through `https://harmonia.dev.d35c.net` without a guest redeploy. Hosts
with the site cache substituter configured can then substitute that path
instead of rebuilding it. Garbage collection remains manual on `tuf`; cache
retention has no automatic pinning in this change.

## Verification

Build all affected outputs:

```bash
nix build .#hp1 .#hp2 .#tuf .#tuf-harmonia-runner
```

Evaluate the integrated guest contract:

```bash
nix eval .#nixosConfigurations.tuf.config.microvm.vms.harmonia.config.config.microvm.storeOnDisk --json
nix eval .#nixosConfigurations.tuf.config.microvm.vms.harmonia.config.config.microvm.shares --json
nix eval .#nixosConfigurations.tuf.config.microvm.vms.harmonia.config.config.services.harmonia.cache.settings --json
nix eval .#nixosConfigurations.tuf.config.microvm.vms.harmonia.config.config.services.caddy.virtualHosts --json
nix eval .#nixosConfigurations.tuf.config.microvm.vms.harmonia.config.config.networking.firewall.allowedTCPPorts --json
nix eval .#nixosConfigurations.tuf.config.microvm.vms.harmonia.config.config.age.secrets --json
```

Expected: `storeOnDisk = false`, both virtiofs shares are read-only, the 4 GiB
`/var` volume is the only volume, Harmonia binds `127.0.0.1:5000` with
`nix_db_path = "/run/host-nix-db/db.sqlite"` and sign key
`/run/agenix/harmonia-signing-key`, Caddy serves only
`harmonia.dev.d35c.net`, and the firewall allows `[ 22 80 443 ]`.

After deployment, checks from a client using hp1 or hp2 as resolver:

```bash
dig @192.168.10.11 harmonia.dev.d35c.net +short
curl -I http://harmonia.dev.d35c.net
curl -I https://harmonia.dev.d35c.net
curl -fsS https://harmonia.dev.d35c.net/nix-cache-info
```

Expected: resolution returns `192.168.10.26`, HTTP redirects to HTTPS with a
certificate valid for the exact name, Harmonia answers `/nix-cache-info`, TCP
5000 is closed on the LAN, and a cached path has a valid narinfo signature.

## Scope

The guest does not build packages, accept write/push requests, expose TCP 5000
or TLS directly on the LAN, request a wildcard certificate, or change guest DNS
away from the site gateway. Backup or restore of the `/var` volume is out of
scope.
