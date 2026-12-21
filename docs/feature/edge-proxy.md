# Edge proxy

## What it provides

The site plan owns one `site.app` definition in `nix/sites/home.nix` with:

- domain `app.d35c.net`;
- VIP `192.168.10.16`;
- proxy management addresses `192.168.10.18` for hp1 and `192.168.10.19`
  for hp2, with VRRP priorities 150 and 100;
- the named upstream map `site.app.upstreams`, containing the Karakeep
  endpoint `192.168.10.22:3000`, the Jellyfin endpoint `192.168.10.23:8096`,
  and the FreshRSS endpoint `192.168.10.24:5000`, matching the fixed addresses
  of the Karakeep, Jellyfin, and FreshRSS guests.

Both hosts derive their local DNS zone from this entry through
`nix/modules/host/app-dns.nix`. Each unbound instance listens on localhost and its
own site address, allows the site LAN, and answers `app.d35c.net` and every
subdomain with the VIP.

`nix/guests/proxy/default.nix` is one host-agnostic guest definition declared under
both hp1 and hp2 with unique MACs (`02:00:00:00:11:02` and
`02:00:00:00:12:02`) and fixed management addresses taken from
`site.app.proxies` (`.18` for hp1 and `.19` for hp2), producing
`.#hp1-proxy-runner` and `.#hp2-proxy-runner`. Each proxy guest has:

- the QEMU hypervisor, 1 vCPU, and 512 MiB of RAM;
- a 4 GiB persistent `/var` volume holding the SSH host key, agenix identity,
  and Caddy certificate/account state;
- `system.stateVersion = "26.11"`;
- the guest baseline (key-only SSH on TCP 22, serial autologin) with a fixed
  `eth0` address, site prefix length, default route, and DNS from the site
  gateway, and no DHCP lease;
- Caddy with TCP 80/443 open and keepalived with VRRP/AH open.

## VRRP VIP and failover

Each proxy runs one keepalived VRRP instance named `app` on `eth0`, using
virtual router ID 51 and initially in `BACKUP` state:

- hp1 uses source address `192.168.10.18`, priority 150, and unicast peer
  `192.168.10.19`;
- hp2 uses source address `192.168.10.19`, priority 100, and unicast peer
  `192.168.10.18`;
- the shared virtual address is `192.168.10.16/24` on `eth0`;
- `services.keepalived.openFirewall` admits VRRP and AH packets.

The `caddy-health` track script runs `systemctl is-active --quiet caddy` every
2 seconds, requires three failures to fall and five successes to rise, and has
weight `-60`. A failed Caddy on hp1 drops its effective priority from 150 to
90, below hp2's 100, so hp2 claims the VIP. Restoring Caddy or hp1 restores
the preferred master through VRRP preemption. Both proxies stay running and
maintain their own certificates whether or not they hold the VIP.

VRRP unicast keeps advertisements confined to the two proxy addresses and
independent of multicast forwarding across the bridge or LAN. Keepalived adds
the VIP and sends gratuitous ARP on transition, so clients keep using
`192.168.10.16` without DNS changes. No VRRP authentication is configured;
this is acceptable only on the trusted site LAN.

When hp1 is unavailable, hp2 keeps serving DNS and the edge, but the Karakeep,
Jellyfin, and FreshRSS upstreams on hp1 are unreachable, so their names return
upstream errors until hp1 returns. When hp2 is unavailable, hp1 continues to
serve DNS, the edge, Karakeep, Jellyfin, and FreshRSS.

## Wildcard TLS

The proxy guest uses a Caddy package built with
`github.com/caddy-dns/route53@v1.6.3` on top of the nixpkgs Caddy 2.11.9. It
serves one wildcard site block for `*.app.d35c.net` and configures:

```caddyfile
tls {
  dns route53
}
```

Each proxy obtains and renews its own `*.app.d35c.net` certificate through
ACME DNS-01 using Route53 credentials from its environment file. Issuance needs
only outbound HTTPS access and Route53 API access; no public A record or
inbound WAN access is required. The apex `app.d35c.net` is not served by the
wildcard certificate.

Plain HTTP requests to `*.app.d35c.net` are redirected to HTTPS with a 308
response by the explicit `http://*.app.d35c.net` block.

## Route table

Inside `https://*.app.d35c.net`, the proxy guest generates one host matcher and
`reverse_proxy` handler per entry in `site.app.upstreams`:

| Host | Action |
| --- | --- |
| `karakeep.app.d35c.net` | `reverse_proxy` to `site.app.upstreams.karakeep` (`192.168.10.22:3000`) |
| `jellyfin.app.d35c.net` | `reverse_proxy` to `site.app.upstreams.jellyfin` (`192.168.10.23:8096`) |
| `freshrss.app.d35c.net` | `reverse_proxy` to `site.app.upstreams.freshrss` (`192.168.10.24:5000`) |
| Any other `*.app.d35c.net` host | `respond "Not found" 404`; never forwarded |

The matcher identifier is derived from the upstream name with an `upstream_`
prefix and hyphens replaced by underscores, so it cannot collide with a
Caddyfile keyword. Future services add an entry to `site.app.upstreams` and
get a route without editing the proxy guest definition or requesting a new
certificate. The Karakeep, Jellyfin, and FreshRSS upstream endpoints match the
fixed addresses declared in their guest site entries, and all are derived from
the same site-plan values.

## Secrets, bootstrap, and rotation

The Route53 credential lives only in `nix/secrets/route53.env.age`, encrypted with
agenix to the administrative key from `nix/lib/keys.nix` and both proxy guests'
SSH host public keys listed in `nix/secrets/agenix-rules.nix`. The Forgejo guest
on tuf reuses the same file and AWS key, adding its persistent SSH host key as
a recipient during its bootstrap. The proxy guest
declares `age.secrets."route53.env"` with identity
`/var/lib/ssh/ssh_host_ed25519_key` on its persistent `/var` volume, mode
`0400`, owner root, and sets `services.caddy.environmentFile` to the decrypted
`/run/agenix/route53.env`. The committed dotenv file contains clearly marked
placeholder values; replace them with deployment-supplied credentials.

Because the guest host keys are created on first boot, deploy in two stages:

1. Deploy a bootstrap revision with the `age.secrets."route53.env"` entry and
   `services.caddy.environmentFile` wiring temporarily removed from
   `nix/guests/proxy/default.nix`, so both proxy guests boot without a secret.
2. Collect `/var/lib/ssh/ssh_host_ed25519_key.pub` from each guest, add both
   keys to `nix/secrets/agenix-rules.nix`, replace and encrypt
   `nix/secrets/route53.env.age` with the real credential (`AWS_ACCESS_KEY_ID`,
   `AWS_SECRET_ACCESS_KEY`, `AWS_REGION=eu-west-1`), restore the wiring, and
   redeploy both hosts.

The IAM user is restricted to the `d35c.net` hosted zone: `ListHostedZones`
and `ListHostedZonesByName` on `*`, `ListResourceRecordSets` and conditional
`ChangeResourceRecordSets` (TXT records matching `_acme-challenge.*`) on
`arn:aws:route53:::hostedzone/<HOSTED_ZONE_ID>`, and `GetChange` on
`arn:aws:route53:::change/*`. The generic bootstrap, rekeying, credential
rotation, and `/var` volume-loss recovery model is described in
[`docs/explainer/secrets.md`](../../docs/explainer/secrets.md).

After any recipient or secret change, rekey from `nix/secrets/` with
`nix run github:ryantm/agenix -- -r -i ~/.ssh/id_ed25519`, redeploy both hosts,
and restart Caddy on both proxies. If a guest `/var` volume is lost, collect
its new `/var/lib/ssh/ssh_host_ed25519_key.pub`, replace its old recipient in
`nix/secrets/agenix-rules.nix`, rekey, and redeploy; Caddy recreates lost
certificate state automatically.

## External prerequisites

- Keep `192.168.10.18`, `192.168.10.19`, `192.168.10.22`, `192.168.10.23`,
  and `192.168.10.24` outside the router DHCP scope and unassigned to any
  other device. They are fixed guest addresses for the two proxy guests and
  the Karakeep, Jellyfin, and FreshRSS service guests, not DHCP reservations.
- Point LAN clients at both resolvers `192.168.10.11` and `192.168.10.12` (or
  configure the router's DNS service accordingly); the repository does not
  change router or client resolver settings.
- Provide a `d35c.net` Route53 hosted zone and a restricted IAM credential for
  DNS-01 challenges.
- Do not expose the edge to inbound WAN traffic or create public A records.

## Verification

Build the host and guest outputs:

```bash
nix build .#hp1 .#hp2 .#hp1-proxy-runner .#hp2-proxy-runner
```

The proxy guest resources and VRRP state are visible with:

```bash
nproc
free -m
ip -br addr show eth0
ip addr show eth0
systemctl status caddy keepalived
```

Certificates and routing are checked from the LAN through the VIP:

```bash
curl -I http://jellyfin.app.d35c.net
curl -I https://jellyfin.app.d35c.net
curl -I https://freshrss.app.d35c.net
curl -I https://karakeep.app.d35c.net
curl -I https://other.app.d35c.net
```

Failover is checked by stopping Caddy on the master, observing the VIP move
and traffic continue, restoring it, and repeating with one proxy guest or host
stopped.
