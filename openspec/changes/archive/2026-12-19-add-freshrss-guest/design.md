# Design

## Context

See `proposal.md` for motivation. The relevant current state:

- Guests are declared once in `nix/sites/home.nix` under `hosts.<node>.guests` and implemented by `nix/guests/<name>/default.nix`, which imports `nix/modules/guest` (SSH baseline, serial console, DHCP-or-fixed `eth0`). `nix/modules/host/guests.nix` injects `site`, `nodeName`, `guest`, and `tap`, and `flake.nix` generates `.#<node>-<guest>-runner` automatically.
- The pinned nixpkgs contains `services.freshrss` (FreshRSS 1.31.0). It configures php-fpm, nginx by default, SQLite by default, and a `freshrss-config` oneshot that creates or reconfigures the instance; it asserts `passwordFile != null` when `authType = "form"` (the default). It does not open firewall ports and leaves nginx listen configuration to the caller.
- The proxy guest in `nix/guests/proxy/default.nix` currently hard-codes one `@jellyfin host ...` matcher and `reverse_proxy` handler inside the `*.app.d35c.net` Caddy vhost, followed by a `handle { respond "Not found" 404 }` fallback. `site.app.upstreams` already exists as a name-to-`host:port` map but only holds `jellyfin`.
- Host app DNS in `nix/modules/host/app-dns.nix` is already a wildcard local zone resolving `app.d35c.net` and all subdomains to the VIP, so no DNS change is needed for a new subdomain.

## Goals / Non-Goals

**Goals:**

- Add FreshRSS as a host-agnostic guest definition deployed under hp1 with the agreed sizing and UI configuration.
- Make edge route generation data-driven from `site.app.upstreams` while preserving existing Jellyfin behaviour, the 404 fallback, and the HTTP-to-HTTPS redirect.
- Store the FreshRSS credential only in the agenix secret store and decrypt it into the service-scoped runtime file.
- Support a two-stage rollout in which the DHCP address is discovered before the edge upstream is fixed.

**Non-Goals:**

- No alternate authentication schemes, TLS on the guest itself, or external identity provider for FreshRSS.
- No per-guest DNS records, DNS-role changes, site-validation changes, flake input changes, or host-module changes.
- No backup/restore of the `/var` volume and no router configuration automation.

## Decisions

### Guest configuration

- `nix/guests/freshrss/default.nix` imports `../../modules/guest` and `agenix.nixosModules.default`, sets `microvm` to QEMU, 1 vCPU, 1024 MiB RAM, and one `/var` volume of `size = 8192` MiB, and uses `system.stateVersion = "26.11"` consistent with the other guests.
- `services.freshrss` keeps the default SQLite database, sets `defaultUser = "freshrss"`, `authType = "form"`, `passwordFile = config.age.secrets."freshrss-password".path`, `baseUrl = "https://freshrss.${site.app.domain}"`, and leaves the API disabled. `internalHostAllowlist` is left empty so FreshRSS keeps its default private-network feed blocking.
- FreshRSS 1.31 enforces a minimum password length of 7 characters, so the original `admin` / `admin` choice cannot be created by the module's CLI and the supplied credential is used instead. The password file comes from agenix at `/run/agenix/freshrss-password`; the `freshrss-config` service runs as user `freshrss` and executes `cat` on the file, so the secret is declared with `owner = "freshrss"` and `mode = "0400"` rather than root ownership.
- The guest declares `age.identityPaths = [ "/var/lib/ssh/ssh_host_ed25519_key" ]` and `age.secrets."freshrss-password"` pointing at `../../secrets/freshrss-password.age`. The encrypted secret is a recipient-scoped agenix file for the administrative key and the guest's persistent SSH host key; the username `freshrss` is non-secret configuration, and the plaintext password is not placed in the Nix store or tracked repository files.
- Because the guest SSH host key is created on first boot on `/var`, a fresh deployment bootstraps it in two steps: first boot the guest without the secret wiring (or with a temporary baseline-only guest definition), collect `/var/lib/ssh/ssh_host_ed25519_key.pub`, add it to `nix/secrets/agenix-rules.nix`, encrypt the secret, then enable the full service and secret wiring. The existing guest from stage 1 already generated this key, so no extra bootstrap boot is needed for this rollout.
- `services.nginx.virtualHosts.freshrss.listen` is explicitly set to `[{ addr = "0.0.0.0"; port = 5000; ssl = false; }]` so nginx listens only on 5000 rather than the nginx default port 80. `networking.firewall.allowedTCPPorts = [ 5000 ]` adds the port alongside the baseline's 22; port 80 is neither listened on nor opened.
- `hosts.hp1.guests.freshrss = { mac = "02:00:00:00:11:03"; }` follows the existing hp1 MAC pattern; the default tap `vm-freshrss` satisfies site validation and the entry omits `address` to stay on DHCP.

### Edge route generation

- Replace the hard-coded Jellyfin matcher in `nix/guests/proxy/default.nix` with generated Caddy snippets, one per entry in `site.app.upstreams`:
  - a host matcher for `<name>.${site.app.domain}` with a Caddy-safe identifier (for example prefix `upstream_` and replace `-` with `_`, avoiding keyword collisions such as `host`), and
  - a `handle @<identifier>` block containing `reverse_proxy <endpoint>`.
- Emit the generated handlers before the existing `handle { respond "Not found" 404 }` fallback. Keep the surrounding wildcard TLS block and the separate `http://*.app.d35c.net` redirect block unchanged.
- Rationale: upstream names already correspond to subdomain labels, so one site-plan entry becomes a route with no proxy code edit. Alternatives considered: adding another hard-coded matcher (smaller diff, repeats for every service) and per-service Caddy vhosts (extra certificate/profile surface, unnecessary).

### Upstream entry and DHCP rollout

- The FreshRSS upstream endpoint is `"<lease-ip>:5000"` in `site.app.upstreams`, because the guest is DHCP and the site entry records only its MAC. The lease address is discovered from the first deployment and pinned with a router DHCP reservation; then the literal endpoint is added to the site plan.
- Rationale: the route must target a stable address, and the guest entry must remain MAC-only per the FreshRSS decision. Alternatives considered: a fixed `address` in the site entry (rejected for this guest in favour of DHCP) and dynamic DNS (no existing mechanism in the repo).

## Risks / Trade-offs

- **DHCP lease drift breaks the edge route** -> Reserve the learned address for the FreshRSS MAC on the router when adding the upstream, and document this as an external prerequisite; if the lease ever changes, update the upstream entry and redeploy both hosts.
- **Guest host-key bootstrap for the secret** -> The agenix secret needs the guest's first-boot SSH host key. Boot the guest once to collect the public key, add it to `agenix-rules.nix`, encrypt the password secret, and then enable the secret wiring and redeploy; document the same bootstrap and volume-loss recovery flow used by the proxy guests.
- **Secret loss or volume replacement** -> The persistent `/var` volume holds the SSH identity. If it is lost, collect the new public key, update `freshrss-password.age` recipients, rekey, and redeploy; the FreshRSS database and state are recreated on `/var` and the default account is recreated by the config service.
- **Stage-1 UI verification through the guest IP can misbehave** -> `baseUrl` already points at `https://freshrss.app.d35c.net`, so links generated before the edge route exists may target the edge host. Verify stage 1 by boot, DHCP lease, service state, and local listener health, then verify the UI through the edge in stage 2.
- **Proxy refactor regression** -> The generated config applies to both proxy guests. Verify Jellyfin routing, HTTP redirect, and 404 for unmatched names against both hosts after the refactor, and check the generated Caddyfile before rollout.
- **Nginx defaults to port 80** -> Explicitly set the vhost listen list and firewall port to 5000, and verify nothing listens on port 80 in the guest.

## Migration Plan

1. Implement the guest definition, hp1 site entry (MAC only), proxy route-generation refactor, and documentation without adding the `freshrss` upstream entry yet.
2. Stage 1: deploy hp1 and boot the FreshRSS guest; read its DHCP lease address and collect `/var/lib/ssh/ssh_host_ed25519_key.pub`.
3. Add the guest host key to `nix/secrets/agenix-rules.nix`, encrypt the supplied password into `nix/secrets/freshrss-password.age`, wire `age.secrets."freshrss-password"` into the guest, and clear the partial state from the failed initial config service before redeploying. Confirm `freshrss-config` succeeds, the default `freshrss` account exists, FreshRSS listens on TCP 5000, and TCP 80 is not served.
4. Reserve the learned lease address for the guest MAC on the router, then add `app.upstreams.freshrss = "<lease-ip>:5000"` to `nix/sites/home.nix`.
5. Stage 2: rebuild and deploy hp1 and hp2 so both proxies pick up the new route; verify `https://freshrss.app.d35c.net`, login with the secret credentials, Jellyfin routing, HTTP redirect, and unmatched-subdomain 404.
6. Rollback: remove the `freshrss` guest entry, guest definition, upstream entry, and secret recipient entry, rekey/replace the secret as needed, then redeploy hp1 and hp2; the persistent `/var` volume can be removed separately if the reader state is no longer wanted.
