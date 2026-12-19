# Design

## Context

See `proposal.md` for motivation. The current repository has one guest (`jellyfin` on hp1) reached by DHCP, one staged unbound role on hp1 with `app.d35c.net` redirected to `site.app = "192.168.10.16"`, and no secret store. `modules/guest` supplies key-only SSH and serial autologin, while guest entry addressing currently defaults to DHCP; `modules/host/guests.nix` evaluates each guest with `site`, `nodeName`, `tap`, and the guest entry. hp2 has no guest inventory and no DNS role.

## Goals / Non-Goals

**Goals:**

- Single-source the `app.d35c.net` edge facts so both hosts' unbound configuration, both proxy guests, and the Jellyfin route cannot drift.
- Keep the edge available during either host's loss using two unprivileged-enough proxy guests, keepalived unicast VRRP, and a floating `.16` VIP.
- Issue and renew wildcard `*.app.d35c.net` certificates with Route53 DNS-01 without exposing credentials in Nix.
- Reuse the existing guest baseline, persistent `/var` identity, and runner generation model.

**Non-Goals:**

- Making Jellyfin redundant; hp1 loss still makes the Jellyfin upstream unreachable even while the edge stays up.
- Changing router DHCP/DNS, client resolver settings, or WAN port forwarding; clients will be pointed at both unbound resolvers manually.
- Issuing a certificate for the apex `app.d35c.net` or routing any service other than Jellyfin.
- Generalizing Caddy configuration into a reusable role before a second consumer exists.

## Decisions

### Site edge data model

Replace the scalar `app` string in `sites/home.nix` with a structured edge definition:

- `domain = "app.d35c.net"` and `address = "192.168.10.16"` for the wildcard zone and VIP.
- `proxies = { hp1 = { address = "192.168.10.18"; priority = 150; }; hp2 = { address = "192.168.10.19"; priority = 100; }; }` for fixed out-of-DHCP-scope management addresses and deterministic VRRP preference.
- `upstreams.jellyfin = "192.168.10.23:8096"` for the first route.

This is the deliberate spec change allowing a named guest service endpoint in the site plan. The Jellyfin guest entry itself remains MAC/tap only. Host DNS configuration reads `site.app.domain`, `site.app.address`; the proxy guest reads `site.app` and, via the host-supplied `nodeName`, selects its own and its peer's addresses and priority. Adding `nodeName` to the guest specialArgs is a small extension of the existing host-injected context; the guest definition remains usable under either node.

### Guest fixed addressing

Guest entries gain an optional `address` field (an IPv4 address). Omitting it preserves the existing DHCP behavior, so Jellyfin stays MAC/tap only. When present, `modules/guest/lan.nix` configures `eth0` with that fixed address, using the site's prefix length, gateway, and gateway DNS, and disables DHCP on the guest. The address remains in the site entry rather than the guest definition so the same guest module stays host- and site-agnostic.

The proxy guest entries set `address` from `site.app.proxies.<node>.address` through the site file's shared binding, avoiding a second literal copy of `.18`/`.19`. These addresses are outside the router's DHCP pool and are not reservations; the router must simply not hand them out. `.23` remains the router DHCP reservation for Jellyfin's DHCP lease. Site validation checks optional guest addresses for IPv4 syntax, uniqueness across the site, and collisions with the gateway, host addresses, and app VIP.

### Shared local DNS on both hosts

Move the inline `roles.dns` configuration out of `hosts/hp1/default.nix` into a shared host module (for example `modules/host/app-dns.nix`) that imports `roles/dns.nix` and configures it from `site.app` and `nodeName`. Both hp1 and hp2 import that module, giving each unbound:

- interfaces on `127.0.0.1` and that node's site address;
- allowed clients `127.0.0.0/8` and `site.lan`;
- `privateDomains = [ site.app.domain ]`;
- `localZones = [ "${site.app.domain}. redirect" ]` and `localData = [ ''"${site.app.domain}. A ${site.app.address}"'' ]`;
- `useAsSystemResolver = false`.

The `redirect` zone type answers both `app.d35c.net` and all subdomains such as `jellyfin.app.d35c.net` with the zone's A record, matching the existing behavior. Single-sourcing replaces the current warning that two hosts must agree on local zones by hand. Router/client cutover is explicitly external; the repository only makes both resolvers answer correctly.

### Proxy guest definition and resources

Add one host-agnostic `guests/proxy/default.nix`, declared under both `hosts.hp1.guests.proxy` and `hosts.hp2.guests.proxy` with unique MACs (following the existing pattern, `02:00:00:00:11:02` and `02:00:00:00:12:02`) and fixed addresses from `site.app.proxies` (`192.168.10.18` and `192.168.10.19`). Both produce `.#hp1-proxy-runner` and `.#hp2-proxy-runner`. Each guest sets:

- QEMU, 1 vCPU, 512 MiB RAM, `system.stateVersion = "26.11"`;
- a small persistent `/var` volume (4 GiB) holding `/var/lib/ssh`, agenix identity material, and `/var/lib/caddy` certificate/account state;
- imports `modules/guest`, the agenix NixOS module, and keepalived/Caddy configuration;
- firewall ports from `services.caddy.openFirewall` (80/443) plus `services.keepalived.openFirewall` (VRRP/AH), on top of the baseline TCP 22.

Keeping this as one guest definition rather than introducing a generic reverse-proxy role mirrors the jellyfin precedent: the second consumer does not exist yet, and the definition is still portable across nodes. The proxy guest does not reference a host file or the bridge.

### Keepalived unicast VRRP

Each proxy guest runs one keepalived VRRP instance on `eth0`:

- both start as `BACKUP`; hp1 priority 150, hp2 priority 100, so hp1 is normally master and preemption restores it after recovery;
- `unicastSrcIp` is the guest's own `.18`/`.19` address and `unicastPeers` contains the other proxy's address, so failover does not depend on multicast forwarding across the Linux bridge or physical LAN;
- `virtualIps` contains `192.168.10.16/${prefixLength}` on `eth0`;
- both use the same `virtualRouterId` and enable `openFirewall`;
- a track script checks the Caddy systemd unit; a failure applies a negative weight sufficient to drop hp1 below hp2's priority (for example weight `-60`), letting the healthy backup claim the VIP. Both proxies remain active/standby for certificate maintenance regardless of who holds the VIP.

Keepalived adds the VIP and emits gratuitous ARP on transition, so clients keep using `.16` without DNS changes. No VRRP authentication is added (simple VRRP auth is weak and not needed on the site LAN); this is recorded as a risk. The health script checks that the Caddy unit is active rather than probing TLS, avoiding startup oscillation while ACME issuance is in flight; a later refinement can add an HTTP health endpoint if needed.

### Caddy build and TLS/routing configuration

Nixpkgs' stock Caddy lacks the Route53 DNS provider, so the guest uses `pkgs.caddy.withPlugins` with `github.com/caddy-dns/route53` pinned to a current version compatible with the nixpkgs Caddy (Caddy 2.10+ requires Route53 provider 1.6+). The plugin version and build hash are pinned in the guest definition.

Caddy serves a single wildcard site block for `*.app.d35c.net` with a DNS challenge using the `route53` provider. Caddy's automatic HTTPS obtains and renews `*.app.d35c.net` independently on each proxy. Within that site, a host matcher for `jellyfin.app.d35c.net` reverse-proxies to `site.app.upstreams.jellyfin`; all other `*.app.d35c.net` hosts receive an error response and are never forwarded. Plain HTTP is handled by Caddy's automatic HTTP-to-HTTPS redirect. Reverse-proxy headers and Jellyfin's known-proxy/base-URL settings are checked during deployment so the UI works through the proxy.

The wildcard block is intentional: future `foo.app.d35c.net` routes need only a new host matcher, not a new certificate. It does not cover the apex `app.d35c.net`, which is not served.

### Agenix secret delivery

Add the `agenix` flake input and module; the repo gains a `secrets/` directory containing `agenix-rules.nix` and an encrypted dotenv file (for example `secrets/route53.env.age`) holding `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, and `AWS_REGION=eu-west-1`. The route53 Caddy provider reads those environment variables directly.

Agenix's NixOS module defaults `age.identityPaths` to the host's `services.openssh.hostKeys`, which the guest baseline already places at `/var/lib/ssh/ssh_host_ed25519_key` on the persistent volume. The guest explicitly references that path and exposes the decrypted file under `/run/agenix/` with mode `0400`, owner root; Caddy consumes it via `services.caddy.environmentFile`. The same secret file is encrypted to the administrative key from `lib/keys.nix` (for editing) and both proxy guests' SSH host public keys. No private key and no cleartext credential enter the repo or Nix store.

Because the guest SSH host keys are generated on first boot, recipient keys are not known in advance. Bootstrap is a two-stage deploy: first bring both proxy guests up with the agenix/Caddy secret wiring gated off, read their host public keys, add them to `agenix-rules.nix`, encrypt the Route53 env file, then enable the secret reference and redeploy both hosts. Losing a guest `/var` volume means reading the new host public key and rekeying the secret; the repository remains the source of truth and the IAM key can be rotated at the same time.

The IAM user policy is restricted to the `d35c.net` hosted zone using the Caddy Route53 provider's documented least-privilege shape: `ListHostedZones`/`ListHostedZonesByName` on `*`, `ListResourceRecordSets` and conditional `ChangeResourceRecordSets` (TXT records matching `_acme-challenge.*`) on the hosted zone ARN, and `GetChange` on `change/*`. The actual hosted zone ID and key values are deployment inputs; the policy is configured in AWS alongside creating the encrypted env file.

### Upstream and Jellyfin spec alignment

The Jellyfin guest's direct DHCP access remains unchanged. `site.app.upstreams.jellyfin` references `192.168.10.23:8096`, and router reservation `.23` keeps that endpoint stable. The `jellyfin-guest` spec delta changes only the statements that previously prohibited a service address in the site plan or implied no proxied endpoint; its resources, transcoding, share, and state requirements are untouched. No Jellyfin guest code or service configuration changes are required.

## Risks / Trade-offs

- **VRRP split-brain if L2 connectivity breaks** → unicast VRRP peers are bound to `.18`/`.19`; both nodes could decide they are master if the LAN partitions while both still reach clients on disconnected segments. Mitigate with a single flat LAN, monitoring gratuitous ARP/duplicate address warnings, and manual repair; client-side impact is contained to the partition.
- **hp1 loss still takes Jellyfin down** → accepted explicitly: DNS and the edge stay available on hp2, while `jellyfin.app.d35c.net` returns an upstream error until hp1 or Jellyfin is restored.
- **Caddy service can be active while certificates are failing** → health track only demotes on a stopped/failed unit; ACME failures are visible in logs and each proxy retries independently. A local HTTPS probe can be added later if needed.
- **First-boot secret bootstrap** → the secret cannot be encrypted to guest host keys before those keys exist; the two-stage deploy is documented and both guests must be booted once before enabling the secret.
- **Lost `/var` volume loses the decryption identity** → re-add the guest's new public key and rekey the encrypted secret; no cleartext backup needed.
- **IAM credential shared by two guests** → either guest compromise permits scoped DNS challenge record changes; rotate the IAM key, re-encrypt the secret, and redeploy both hosts if compromised.
- **Wildcard certificate duplicate rate limits** → two independent renewals per cycle is small; use ACME staging during initial rollout if needed, then switch to production.
- **Site edge structure is a breaking internal change** → update all `site.app` consumers (`hosts/hp1`, `hosts/hp2`, proxy guest, docs/spec tests) in one change; site validation does not yet validate the new edge fields, so a typo is caught by evaluation/build rather than a dedicated validator.
- **Router address management and client resolver config are external** → document that `.18`/`.19` must stay outside the DHCP scope with no reservation, `.23` is the Jellyfin DHCP reservation, and dual resolver configuration is manual; a DHCP scope overlap with `.18`/`.19` breaks VRRP/DNS as designed.

## Migration Plan

1. External prerequisites: ensure `.18` and `.19` are outside the router DHCP scope and not assigned to other devices, confirm `.23` is reserved for Jellyfin, and create/identify the Route53 hosted zone and restricted IAM user credentials.
2. Land the config changes: optional fixed guest addressing and validation, structured `site.app`, shared unbound module on hp1/hp2, agenix input and secrets scaffold, `guests/proxy/default.nix`, and both site entries. Build `.#hp1-proxy-runner`, `.#hp2-proxy-runner`, `.#hp1`, and `.#hp2`.
3. Deploy hp1 and hp2 with the edge changes and the proxy secret wiring disabled for bootstrap; verify unbound answers on both `.11` and `.12`, and that both proxy guests have fixed `.18`/`.19` addresses.
4. Read each proxy guest's `/var/lib/ssh/ssh_host_ed25519_key.pub`, add both public keys plus the admin key to `secrets/agenix-rules.nix`, create/encrypt the Route53 env file, enable the agenix secret wiring, and redeploy both hosts.
5. Verify TLS issuance and routing: both proxies show a valid wildcard cert; `https://jellyfin.app.d35c.net` reaches Jellyfin through the VIP; an unmatched subdomain is not forwarded; HTTP redirects to HTTPS; `jellyfin.app.d35c.net` resolves via both unbound instances.
6. Verify failover: stop Caddy on the master and observe keepalived moving `.16`; start it again; stop/power off one proxy or host and confirm the survivor serves DNS and the edge; restart and confirm preemption back to hp1.
7. Rollback: redeploy both hosts without the proxy guests/edge changes (revert the change commit), or stop `microvm@proxy` on each host. Remove the `/var/lib/microvms/proxy` volumes manually if the guest state is no longer desired; revert the agenix recipients/secret and IAM user separately.

## Open Questions

- Exact `d35c.net` hosted zone ID and IAM key values are deployment inputs; the hosted zone ID can be recorded in non-secret site/guest config or left to provider discovery, and the key values live only in the encrypted env file.
- Whether to run ACME against Let's Encrypt staging during first rollout is an operational choice that does not affect the design.
