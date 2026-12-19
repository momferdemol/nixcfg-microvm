# Tasks

## 1. Site edge definition and dual-host DNS

- [ ] 1.1 Replace the scalar `site.app` value in `sites/home.nix` with the structured edge definition: domain `app.d35c.net`, VIP `192.168.10.16`, hp1 proxy `{ address = "192.168.10.18"; priority = 150; }`, hp2 proxy `{ address = "192.168.10.19"; priority = 100; }`, and upstream `jellyfin = "192.168.10.23:8096"`; update existing `site.app` consumers in hp1 and verify `nix-instantiate --parse sites/home.nix` and hp1 evaluation succeed.
- [ ] 1.2 Add a shared host module (for example `modules/host/app-dns.nix`) that imports `roles/dns.nix` and configures unbound from `site.app` and `nodeName` for interfaces, allowed clients, private domain, redirect zone, and A record; import it on both hp1 and hp2 and remove the inline DNS configuration from hp1; verify both host evaluations expose the same app zone with each node's site address and `useAsSystemResolver = false`.
- [ ] 1.3 Update `docs/feature/dns-resolver.md` and `docs/explainer/site-topology.md` to describe the dual-host `app.d35c.net` zone and the deliberate named-service-endpoint extension of the site plan; verify the documented claims match the evaluated hp1 and hp2 configurations and existing links still resolve.

## 2. Proxy guest, keepalived, and Caddy

- [ ] 2.1 Extend `modules/host/guests.nix` so guest evaluations also receive `nodeName`, and update the guest contract docs (`guests/README.md`, `docs/explainer/guest-model.md`) with how node-keyed site data is supplied without host-file coupling; verify `nix build .#hp1-jellyfin-runner` still succeeds and the proxy guest can read its own site entry in a later evaluation.
- [ ] 2.2 Create `guests/proxy/default.nix` importing `modules/guest` with QEMU, 1 vCPU, 512 MiB RAM, a 4 GiB `/var` volume, and `system.stateVersion = "26.11"`, and declare `proxy` under both hp1 and hp2 with unique MACs; verify site validation passes and `nix build .#hp1-proxy-runner .#hp2-proxy-runner` succeeds with the expected resources and volumes.
- [ ] 2.3 Pin a Caddy package built with the compatible `github.com/caddy-dns/route53` plugin and configure Caddy in the proxy guest for the wildcard `*.app.d35c.net` site with Route53 DNS-01, a `jellyfin.app.d35c.net` host-matcher route to `site.app.upstreams.jellyfin`, an error response for other subdomains, HTTP-to-HTTPS redirect, and Caddy firewall ports; verify both runners build and the evaluated Caddy configuration contains the wildcard, TLS DNS provider, route, fallback, and ports.
- [ ] 2.4 Configure keepalived on both proxy guests with one unicast VRRP instance on `eth0` using `site.app.proxies` priority/addresses, peer address, shared `virtualRouterId`, VIP `/32` or site-prefix address, `openFirewall`, and a Caddy service-health track script with negative weight; verify both evaluated configurations match the site data and the runners build.
- [ ] 2.5 Add `docs/feature/edge-proxy.md` documenting the proxy guest, VRRP VIP, TLS wildcard, route table, and failover behavior; link it from `README.md`, and update `docs/feature/jellyfin-guest.md` to reflect `jellyfin.app.d35c.net` access and the removed reverse-proxy/TLS scope exclusion; verify links resolve and no stale "no reverse proxy or TLS" claim remains.

## 3. Agenix secret delivery and IAM policy

- [ ] 3.1 Add the `agenix` flake input and wire its NixOS module into proxy guest evaluation; create the `secrets/` directory and `secrets/agenix-rules.nix` with the administrative key from `lib/keys.nix` as a recipient; verify `nix flake lock` succeeds and the proxy guest evaluation includes the agenix module options.
- [ ] 3.2 Configure the proxy guest's `age.secrets` entry for `secrets/route53.env.age` using `/var/lib/ssh/ssh_host_ed25519_key` as identity, mode `0400` owner root, and point `services.caddy.environmentFile` at the decrypted path; create the encrypted dotenv file with the required `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, and `AWS_REGION=us-east-1` entries using deployment-supplied values or a clearly marked placeholder to be replaced before final deployment; verify both runners build, `rg` finds no cleartext AWS key values outside the encrypted file, and the evaluated Caddy environment file path points at the agenix secret path.
- [ ] 3.3 Document the two-stage host-key bootstrap, least-privilege Route53 IAM policy (hosted zone ARN, `_acme-challenge.*` TXT condition, list/get permissions), rekeying/rotation procedure, and volume-loss recovery in the edge-proxy feature page and a `secrets/` README; verify the policy matches the provider's documented actions and every documented command references existing paths.

## 4. Deployment and integration verification

- [ ] 4.1 Confirm external prerequisites before deploying: router DHCP reservations for `.18` (hp1 proxy MAC), `.19` (hp2 proxy MAC), and `.23` (Jellyfin), plus an existing `d35c.net` Route53 hosted zone with the restricted IAM credential; verify `nix build .#hp1 .#hp2 .#hp1-proxy-runner .#hp2-proxy-runner` succeeds and all four outputs build.
- [ ] 4.2 Deploy a bootstrap revision with the proxy agenix secret wiring disabled on both hosts; verify `microvm@proxy` is active on hp1 and hp2, each guest has its reserved address `.18`/`.19`, and collect both guests' `/var/lib/ssh/ssh_host_ed25519_key.pub` public keys.
- [ ] 4.3 Add both proxy guest host public keys to `secrets/agenix-rules.nix`, encrypt the real Route53 dotenv secret, enable the agenix secret wiring, and redeploy both hosts; verify both guests decrypt the secret, the decrypted file is root-only under `/run/agenix/`, and Caddy is active on both with its environment loaded.
- [ ] 4.4 Verify DNS HA from the LAN: `dig @192.168.10.11 app.d35c.net +short` and `dig @192.168.10.12 jellyfin.app.d35c.net +short` both return `192.168.10.16`, and each host's unbound listens only on localhost plus its site address while accepting the site LAN.
- [ ] 4.5 Verify TLS and routing: a request to `https://jellyfin.app.d35c.net` through the VIP returns the Jellyfin interface with a certificate valid for the wildcard, HTTP requests redirect to HTTPS, an unmatched `*.app.d35c.net` name is not forwarded, and both proxy guests hold a valid wildcard certificate without any public A record or inbound WAN access.
- [ ] 4.6 Verify failover and persistence: stopping Caddy on hp1 moves `.16` to hp2 and traffic continues; restoring hp1 returns the VIP; stopping hp1 leaves hp2 serving DNS and the edge (while Jellyfin upstream errors); restarting a proxy guest preserves its SSH host key, agenix identity, and certificate state under `/var`, and it still decrypts the secret.

## Workflow follow-up

- Archive the change after applying and verifying all tasks, syncing the spec deltas and recording the final state.
