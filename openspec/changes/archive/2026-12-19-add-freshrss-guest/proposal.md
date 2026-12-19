# Proposal

## Why

The site has no RSS reader, and the existing edge proxy only knows how to route the hard-coded Jellyfin upstream. Adding a FreshRSS guest gives LAN users a self-hosted reader while generalizing edge routing so later services need only a site-plan upstream entry.

## What Changes

- Declare a `freshrss` guest under `hp1` with a unique MAC and DHCP networking, producing `.#hp1-freshrss-runner` and the `microvm@freshrss` host service.
- Add `nix/guests/freshrss/default.nix` with 1 vCPU, 1024 MiB RAM, an 8 GiB persistent `/var` volume, and `system.stateVersion = "26.11"`.
- Enable `services.freshrss` with SQLite, form authentication for the default `freshrss` user, `baseUrl` set to `https://freshrss.<app.domain>`, and the API disabled.
- Store the FreshRSS password only as an agenix-encrypted secret in `nix/secrets/freshrss-password.age`, decryptable by the administrative key and the guest's persistent SSH host key; the decrypted file is owned by the FreshRSS service user with mode `0400`. Cleartext credentials do not enter the Nix store or committed repository files.
- Serve the guest UI with nginx on TCP 5000, keep TCP 80 unused and closed for a later service, and open only the baseline SSH port plus TCP 5000 in the guest firewall.
- **Refactor** the proxy guest to generate one host matcher and `reverse_proxy` handler per entry in `site.app.upstreams`, preserving the HTTP-to-HTTPS redirect and the 404 fallback for unconfigured `*.app.d35c.net` names.
- Add the `freshrss` upstream entry to `site.app.upstreams` after the first deployment reveals its DHCP lease address; the wildcard app DNS zone itself does not change.
- Update the edge-proxy and guest documentation plus the README to cover the new guest, the generalized upstream routing, and the two-stage DHCP deployment with a router reservation.

## Capabilities

### New Capabilities

- `freshrss-guest`: the FreshRSS guest's DHCP identity, resources, persistent state, agenix-backed UI authentication, port 5000 listener, and LAN access through the app edge.

### Modified Capabilities

- `edge-proxy`: request routing is derived from the configured `site.app.upstreams` entries instead of only a hard-coded Jellyfin route, while retaining non-forwarding for unconfigured subdomains and HTTP-to-HTTPS redirect.

## Impact

Affected files: `nix/guests/freshrss/default.nix`, `nix/guests/proxy/default.nix`, `nix/sites/home.nix`, `nix/secrets/agenix-rules.nix`, `nix/secrets/freshrss-password.age`, `nix/secrets/README.md`, `docs/feature/freshrss-guest.md`, `docs/feature/edge-proxy.md`, `README.md`, and `nix/guests/README.md` if the example contract needs updating. No flake input, host module, site-validation, or DNS-role changes are required. Deployment requires router-side DHCP work after the initial guest boot and a two-step secret bootstrap for the guest SSH host key.
