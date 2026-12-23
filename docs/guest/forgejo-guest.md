# Forgejo guest

## What it provides

`nix/guests/forgejo/default.nix` is a host-agnostic guest definition declared
as `hosts.tuf.guests.forgejo` with MAC `02:00:00:00:13:01` and fixed address
`192.168.10.25` (taken from `site.dev.services.forgejo.address`). The tuf host
generates `.#tuf-forgejo-runner` and a `microvm@forgejo` service in the same
way as for any other guest.

The guest definition sets:

- the QEMU hypervisor with 2 vCPUs and 3072 MiB of RAM (3072 MiB avoids the
  QEMU microvm bug that can hang or corrupt boot at exactly 2048 MiB);
- a 32 GiB `/var` volume for repositories, the SQLite database, generated
  Forgejo secrets, Caddy certificate state, and the SSH host key;
- `system.stateVersion = "26.11"`;
- `services.forgejo` with the rolling `pkgs.forgejo` package (17.0.2 in the
  pinned nixpkgs) rather than the module's `forgejo-lts` default, SQLite
  storage at `/var/lib/forgejo/data/forgejo.db`;
- Forgejo HTTP on loopback `127.0.0.1:3000`, with `DOMAIN` and `SSH_DOMAIN`
  set to `forgejo.dev.d35c.net`, `ROOT_URL` set to
  `https://forgejo.dev.d35c.net/`, `SSH_PORT` set to 22, secure session
  cookies, and `service.DISABLE_REGISTRATION = true`;
- TCP 80 and 443 in the guest firewall for Caddy, in addition to the
  baseline's TCP 22; TCP 3000 stays bound to loopback and is not opened.

The `site.dev` map owns the service address and port; the guest takes its
address from the site entry and its HTTP port from
`site.dev.services.forgejo.port`. The retired placeholder `192.168.10.17`
remains unused.

## Behaviour

The site entry declares the fixed address `192.168.10.25`, so the baseline
guest module configures `eth0` statically with the site prefix length `/24`,
default route, and DNS servers from the site gateway; DHCP is disabled. The
address stays fixed across guest restarts and rebuilds without depending on a
DHCP lease.

Forgejo listens only on `127.0.0.1:3000`; LAN clients reach it through the
guest-local Caddy HTTPS listener on `forgejo.dev.d35c.net`. The local dev zone
on hp1 and hp2 resolves `forgejo.dev.d35c.net` directly to `192.168.10.25`, so
both HTTPS on TCP 443 and SSH on TCP 22 reach the guest without a proxy hop.
LAN clients must use hp1 or hp2 as their resolver to resolve the dev name; the
router resolver does not serve it until cutover. See
[`docs/feature/dns-resolver.md`](../feature/dns-resolver.md).

## Guest-local HTTPS and certificate

Caddy runs inside the guest using the same Route53-enabled build helper
(`nix/lib/caddy-route53.nix`) as the proxy guests. It serves only the exact
name `forgejo.dev.d35c.net` (no `*.dev.d35c.net` wildcard) with `tls { dns
route53 }`, a short propagation delay and public resolvers for the DNS-01
check, redirects `http://forgejo.dev.d35c.net` to HTTPS, and
reverse-proxies to `127.0.0.1:3000` (the mapped port from
`site.dev.services.forgejo.port`).
The certificate is obtained and renewed through ACME DNS-01 using the
site's shared Route53 credential; issuance needs only outbound HTTPS and
Route53 access, not a public A record or inbound WAN traffic. Caddy listens on
TCP 80 and 443; TCP 3000 stays on loopback.

The credential reuses the existing agenix secret
`nix/secrets/route53.env.age` shared with both proxy guests and the Harmonia
cache guest, since they use the same AWS access key and `d35c.net` hosted zone.
In `nix/secrets/agenix-rules.nix` the `route53.env.age` recipient list contains
the administrative keys, both proxy guest host keys, the tuf Forgejo guest host
key, and the tuf Harmonia guest host key (added during the Harmonia guest's
first-boot bootstrap and now listed in the rule). The guest declares `age.secrets."route53.env"` with
identity `/var/lib/ssh/ssh_host_ed25519_key` on the persistent `/var` volume,
mode `0400`, owner root, and sets `services.caddy.environmentFile` to the
decrypted `/run/agenix/route53.env`. The committed dotenv file contains clearly marked
placeholder values; replace them with deployment-supplied credentials
(`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_REGION=eu-west-1`). The IAM
user should be restricted as described in
[`docs/feature/edge-proxy.md`](../feature/edge-proxy.md) to
`_acme-challenge.*` TXT changes in the `d35c.net` hosted zone.

## Secret bootstrap and rotation

The guest's SSH host key is created on first boot, so a fresh deployment uses
the two-stage bootstrap from
[`docs/explainer/secrets.md`](../explainer/secrets.md):

1. Deploy a bootstrap revision of `tuf` with the guest's agenix module, the
   `age.secrets."route53.env"` declaration, and Caddy's `environmentFile`
   wiring temporarily removed (or with Caddy disabled), so the guest boots and
   creates `/var/lib/ssh/ssh_host_ed25519_key`.
2. Collect `/var/lib/ssh/ssh_host_ed25519_key.pub` from the guest and add that
   public key to the `route53.env.age` entry in `nix/secrets/agenix-rules.nix`
   alongside the administrative keys, both proxy guest keys, the tuf Forgejo
   guest key, and the tuf Harmonia guest key. The same bootstrap pass adds the
   Harmonia key to `harmonia-signing-key.age` as well, because the Harmonia
   guest consumes two secrets (`route53.env` and `harmonia-signing-key`).
3. From `nix/secrets/`, rekey the shared Route53 file to include the new
   recipient (or replace the placeholder with the real credential using `-e`,
   which re-encrypts to all configured recipients), and create or rekey
   `harmonia-signing-key.age` with its private binary-cache key:

   ```bash
   cd nix/secrets
   nix run github:ryantm/agenix -- -r -i ~/.ssh/id_ed25519
   printf '%s\n' '<private-binary-cache-key>' |
     nix run github:ryantm/agenix -- -e harmonia-signing-key.age -i ~/.ssh/id_ed25519
   ```

4. Restore the agenix and Caddy wiring in `nix/guests/forgejo/default.nix` and
   the full Harmonia wiring in `nix/guests/harmonia/default.nix`, redeploy
   `tuf` (and the proxy hosts if the ciphertext changed), and verify
   `/run/agenix/route53.env` exists with mode `0400` owned by root and that
   Caddy obtains the certificates for `forgejo.dev.d35c.net` and
   `harmonia.dev.d35c.net`.

To rotate the credential, re-encrypt `route53.env.age` with the new value
(`-e`), redeploy `tuf` and both proxy hosts, verify the consumers work, then
retire the old key at AWS. After any recipient change, rekey from
`nix/secrets/`:

```bash
cd nix/secrets
nix run github:ryantm/agenix -- -r -i ~/.ssh/id_ed25519
```

Redeploy all consumers (`tuf`, including both the Forgejo and Harmonia guests,
and both proxies) afterward so activation decrypts the new ciphertext, and
restart Caddy if needed. The `route53.env` file and AWS key are shared across
the proxy guests, the Forgejo guest, and the Harmonia guest.

## Volume-loss recovery

If the guest's `/var` volume is lost or replaced, the guest generates a new SSH
host key, loses its repositories and SQLite database, and cannot decrypt the
existing secret:

1. Boot the guest and collect its new
   `/var/lib/ssh/ssh_host_ed25519_key.pub`.
2. Replace the old Forgejo recipient in the `route53.env.age` entry in
   `nix/secrets/agenix-rules.nix` with the new public key. If the lost volume
   is the Harmonia guest's, replace its recipient in both `route53.env.age` and
   `harmonia-signing-key.age`.
3. Rekey the affected secrets from `nix/secrets/` with
   `nix run github:ryantm/agenix -- -r -i ~/.ssh/id_ed25519`, or re-encrypt
   them with their credential values.
4. Redeploy `tuf` and both proxy hosts, verify the secrets decrypt, recreate
   the admin account with `forgejo admin user create`, and allow Caddy to
   reissue the certificates. Restore any repository data from external backups
   if available; backup and restore of `/var` remain out of scope.

## Authentication and first admin account

Registration is disabled, so no accounts can be created through the web UI.
The single admin account uses local username/password login and is created
manually with the Forgejo CLI over root SSH after the guest boots:

```bash
ssh root@192.168.10.25
forgejo admin user create \
  --username <username> \
  --password '<password>' \
  --email <email> \
  --admin
```

The password is supplied interactively on the guest and is not stored in the
guest definition, the Nix store, or tracked repository files. Log in through
`https://forgejo.dev.d35c.net/`. No SMTP or OAuth/SSO provider is configured.

Git over SSH uses the guest's shared OpenSSH daemon on TCP 22 as the
`forgejo` service user; the module adds `Match User forgejo` with
`AcceptEnv GIT_PROTOCOL` while root administrative SSH remains key-only. Clone
URLs use `forgejo@forgejo.dev.d35c.net:<user>/<repo>.git`.

## Persistent state and generated secrets

`/var` holds the repositories, SQLite database, generated Forgejo secrets,
Caddy certificate state, and the SSH host key. Replacing the guest's NixOS
generation or restarting it preserves that state.

On first initialization the Forgejo secret bootstrap generates `SECRET_KEY`,
`JWT_SECRET`, and `INTERNAL_TOKEN` under
`/var/lib/forgejo/custom/conf/`, readable only by the `forgejo` service user.
Later restarts and rebuilds reuse the existing values. No cleartext value is
stored in tracked repository files or the Nix store.

## Verification

Build all affected outputs:

```bash
nix build .#hp1 .#hp2 .#tuf .#tuf-forgejo-runner
```

The evaluated integrated contract was verified with:

```bash
nix eval .#nixosConfigurations.hp1.config.services.unbound.settings.server.local-data --json
nix eval .#nixosConfigurations.hp2.config.services.unbound.settings.server.local-data --json
nix eval .#nixosConfigurations.tuf.config.services.unbound.enable --json
```

Observed results:

- hp1 and hp2 unbound `local-data` both contain
  `"forgejo.dev.d35c.net. A 192.168.10.25"`; `local-zone` is
  `app.d35c.net. redirect` plus `dev.d35c.net. static`, and both dev and app
  domains are in `private-domain`.
- `tuf` has `services.unbound.enable = false`, has no `roles.dns` option
  defined, and its only microVM is `forgejo`.
- The Forgejo guest firewall allows `[ 22 80 443 ]` (port 3000 is absent),
  Forgejo listens on `127.0.0.1:3000`, and the evaluated Caddy configuration
  has only `forgejo.dev.d35c.net` (no wildcard), `tls { dns route53 }`,
  `reverse_proxy 127.0.0.1:3000`, and the HTTP-to-HTTPS 308 redirect.
- The guest keeps the baseline key-only root SSH settings
  (`PasswordAuthentication = false`, `PermitRootLogin = prohibit-password`,
  persistent `/var/lib/ssh/ssh_host_ed25519_key`) and adds `Match User forgejo`
  for git over SSH.
- The proxy guests still configure only `*.app.d35c.net` with no
  `dev.d35c.net` host, certificate, or upstream. Their only change is using
  the shared `nix/lib/caddy-route53.nix` Caddy build helper.

After deployment, LAN checks from a client using hp1 or hp2 as resolver:

```bash
dig @192.168.10.11 forgejo.dev.d35c.net +short
curl -I http://forgejo.dev.d35c.net
curl -I https://forgejo.dev.d35c.net
ssh forgejo@forgejo.dev.d35c.net
```

Expected: resolution returns `192.168.10.25`, HTTP redirects to HTTPS with a
certificate valid for the exact name, and SSH reaches the guest's OpenSSH on
TCP 22.

## Scope

The guest does not configure SMTP, OAuth/SSO, Forgejo Actions, Git LFS,
federation, a proxy guest route, or public WAN exposure. The fixed
`192.168.10.25` address must remain outside the router's DHCP pool and
unassigned to other devices. Backup or restore of the `/var` volume is out of
scope.
