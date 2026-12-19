# Tasks

## 1. FreshRSS guest definition and docs

- [x] 1.1 Create `nix/guests/freshrss/default.nix` importing `../../modules/guest`, with QEMU, 1 vCPU, 1024 MiB RAM, an 8 GiB `/var` volume, `system.stateVersion = "26.11"`, `services.freshrss` (SQLite, form auth, `baseUrl = "https://freshrss.${site.app.domain}"`, API disabled), nginx listening only on `0.0.0.0:5000`, and firewall TCP 5000; verify by evaluating the guest configuration for the expected resources, service options, listen port, and no port 80 listener
- [x] 1.2 Add `hosts.hp1.guests.freshrss = { mac = "02:00:00:00:11:03"; };` to `nix/sites/home.nix` without `address` or `tap`; verify site validation succeeds and `.#hp1-freshrss-runner` evaluates as a flake package while the site entry remains MAC-only
- [x] 1.3 Write `docs/feature/freshrss-guest.md` and link it from the README feature list, covering the DHCP identity, resources, agenix-backed UI credentials, port 5000, and the two-stage DHCP/upstream rollout; verify the documented values match the guest definition and no port 80 claim is contradicted
- [x] 1.4 Wire the FreshRSS credential secret: add the guest SSH host public key to `nix/secrets/agenix-rules.nix`, encrypt `nix/secrets/freshrss-password.age` from the supplied credentials, configure the guest with `agenix.nixosModules.default`, `defaultUser = "freshrss"`, `age.secrets."freshrss-password"` with `owner = "freshrss"` and `mode = "0400"`, and document the bootstrap/rotation flow in `nix/secrets/README.md`; verify the rendered guest configuration uses the secret path with no cleartext password and the secret decrypts for the guest

## 2. Proxy route generation refactor

- [x] 2.1 Replace the hard-coded Jellyfin matcher in `nix/guests/proxy/default.nix` with generated host matchers and `reverse_proxy` handlers for every entry in `site.app.upstreams` using Caddy-safe matcher identifiers, keeping the 404 fallback and HTTP-to-HTTPS redirect; verify the generated Caddy configuration contains the Jellyfin route, the 404 fallback, and the redirect, and that `.#hp1-proxy-runner` and `.#hp2-proxy-runner` build
- [x] 2.2 Update `docs/feature/edge-proxy.md` so the route table and prerequisites describe routes derived from `site.app.upstreams`, the FreshRSS route entry, and the router DHCP reservation requirement; verify the prose matches the generated routing behavior

## 3. Stage 1 DHCP rollout

- [x] 3.1 Deploy hp1 with the FreshRSS guest definition, the hp1 guest entry, and the proxy refactor, without adding `site.app.upstreams.freshrss` yet; verify `microvm@freshrss` is active, the guest obtains a DHCP lease, `freshrss-config` succeeds and creates the `freshrss` user, FreshRSS is listening on TCP 5000, and TCP 80 is not served
- [x] 3.2 Reserve the learned DHCP lease address for MAC `02:00:00:00:11:03` on the router and add `site.app.upstreams.freshrss = "<lease-ip>:5000"` to `nix/sites/home.nix`; verify the site plan evaluates with the new upstream entry and both proxy guest configurations include the FreshRSS host matcher and upstream target

## 4. Stage 2 deployment and integration checks

- [x] 4.1 Rebuild and deploy both hp1 and hp2 with the FreshRSS upstream entry; verify both `microvm@proxy` services are active and Caddy is running on both proxies with the FreshRSS route configured
- [x] 4.2 Verify `https://freshrss.app.d35c.net` returns the FreshRSS interface and login accepts `freshrss` with the password from the secret, and that `http://freshrss.app.d35c.net` redirects to HTTPS; verify `https://jellyfin.app.d35c.net` still forwards to Jellyfin and `https://other.app.d35c.net` still returns 404
- [x] 4.3 Verify `freshrss.app.d35c.net` resolves to the edge VIP through the site resolver, restart the FreshRSS guest and confirm `/var` state and SSH host key persist, and confirm TCP 80 remains unserved on the guest

## Workflow follow-up

- Archive the change after deployment verification and review are satisfied.
