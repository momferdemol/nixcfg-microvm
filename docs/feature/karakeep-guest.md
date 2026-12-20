# Karakeep guest

## What it provides

`nix/guests/karakeep/default.nix` is a host-agnostic guest definition declared
as `hosts.hp1.guests.karakeep` with MAC `02:00:00:00:11:04` and fixed address
`192.168.10.22`. The host generates `.#hp1-karakeep-runner` and a
`microvm@karakeep` service in the same way as for any other guest.

The guest definition sets:

- the QEMU hypervisor with 2 vCPUs and 3072 MiB of RAM (3072 MiB avoids the
  QEMU microvm bug that can hang or corrupt boot at exactly 2048 MiB);
- a 16 GiB `/var` volume for the Karakeep database, stored assets and
  screenshots, generated settings, and the SSH host key;
- `system.stateVersion = "26.11"`;
- Karakeep with its bundled Meilisearch full-text search service and headless
  browser crawler enabled (the NixOS module defaults), `NEXTAUTH_URL` set to
  `https://karakeep.app.d35c.net`, and the new-release check disabled;
- TCP 3000 in the guest firewall, in addition to the baseline's TCP 22.

No AI inference credentials are configured, so automatic AI tagging is skipped
while bookmarks, archiving, screenshots, and Meilisearch search remain
available. Meilisearch listens only on `localhost:7700` and the browser
debugging endpoint only on `127.0.0.1:9222`; neither is exposed on the LAN.

## Behaviour

The site entry declares the fixed address `192.168.10.22`, so the baseline
guest module configures `eth0` statically with the site prefix length `/24`,
default route, and DNS servers from the site gateway; DHCP is disabled. The
address stays fixed across guest restarts and rebuilds without depending on a
DHCP lease.

The Karakeep web interface listens on TCP 3000 at `192.168.10.22`. Reach it
directly at `http://192.168.10.22:3000` for listener checks; because
`NEXTAUTH_URL` is HTTPS, authentication cookies are secure-only, so use the
HTTPS edge address for signing in. The site edge publishes the guest as
`https://karakeep.app.d35c.net` through the [edge proxy](edge-proxy.md). The
wildcard app DNS zone resolves all `*.app.d35c.net` names to the VIP, and
`site.app.upstreams.karakeep` is `192.168.10.22:3000`, matching the guest's
fixed address.

Create the initial Karakeep account through the UI after deployment. Signups
are open by default; to close them after account creation, set
`DISABLE_SIGNUPS = "true"` in `services.karakeep.extraEnvironment` and redeploy
`hp1`.

## Generated secrets

The first `karakeep-init` run creates `/var/lib/karakeep/settings.env` on the
persistent `/var` volume with generated `NEXTAUTH_SECRET` and
`MEILI_MASTER_KEY` values, owned by the `karakeep` service user with
owner-only permissions. The file is reused on later restarts and rebuilds. No
cleartext secret is stored in tracked repository files or the Nix store, and
no agenix secret or first-boot host-key bootstrap is needed.

Replacing or losing the `/var` volume loses the bookmarks, the generated
secrets, and the SSH host key: existing sessions are invalidated, Meilisearch
must re-index, and the initial account is recreated. Backup and restore of the
`/var` volume are out of scope.

## Scope

The guest does not configure AI tagging, OAuth, SMTP, or S3 asset storage and
is not exposed to the public WAN. The guest entry declares the fixed
`192.168.10.22` address, which must remain outside the router's DHCP pool and
unassigned to other devices; no per-guest DNS record is added, and backup or
restore of the `/var` volume is out of scope.
