# Harmonia binary cache

## What it provides

The site publishes `tuf`'s host Nix store as a private HTTPS binary cache at
`https://harmonia.dev.d35c.net` using a host-agnostic `harmonia` guest. Packages
copied into `tuf`'s `/nix/store` become serveable immediately without rebuilding
or redeploying the guest.

- The `harmonia` guest is declared on `tuf` with MAC `02:00:00:00:13:02` and
  fixed address `192.168.10.26` from `site.dev.services.harmonia`.
- Its `/nix/store` and `/nix/var/nix/db` come from read-only virtiofs shares of
  `tuf`'s host directories, so it has no guest-local Nix store disk.
- Harmonia binds only to `127.0.0.1:5000` (the mapped
  `site.dev.services.harmonia.port`), while guest-local Caddy serves
  `https://harmonia.dev.d35c.net` using an exact-name Route53 DNS-01
  certificate and redirects plain HTTP to HTTPS.
- Narinfo responses are signed with a dedicated binary-cache key stored in
  `nix/secrets/harmonia-signing-key.age`. Only its public key is declared in
  the site plan and trusted by hosts.
- All three hosts append `https://harmonia.dev.d35c.net` to
  `nix.settings.extra-substituters` and the cache public key to
  `nix.settings.extra-trusted-public-keys` while retaining the NixOS defaults
  such as `https://cache.nixos.org/`.
- `tuf` trusts `root` and `operator` as Nix users so a workstation can upload
  closures over `ssh-ng` as `operator`; no other host adds `operator`.
- Garbage collection remains manual on `tuf`; no automatic cache retention or
  pinning is part of this change.

The guest definition and its bootstrap/verification details are documented in
[`docs/guest/harmonia-guest.md`](../guest/harmonia-guest.md).

## Cache URL and host configuration

The site plan carries the cache name, URL, and public signing key under the
shared cache definition. The host Nix client settings are configured in the
host baseline (`nix/modules/host/base.nix`) from those site values using the
`extra-*` settings, so the effective list keeps the NixOS defaults and appends
the site cache:

- substituter: `https://harmonia.dev.d35c.net`
- trusted cache key name: `harmonia.dev.d35c.net-1`
- priority advertised by Harmonia: `50`

`tuf` additionally sets `nix.settings.trusted-users = [ "root" "operator" ]`;
hp1 and hp2 keep the default trusted users with only `root`.

## Upload workflow

Build or have a closure available on a workstation, then copy it to `tuf` using
the administrative `operator` SSH key. No root SSH is used:

```bash
nix copy --to ssh-ng://operator@tuf /run/current-system
```

Use a narrower installable or store path for a specific package instead of the
whole system. Uploading requires `operator` to be a trusted Nix user on `tuf`,
which is why that setting is scoped to `tuf` only. Once the paths are in `tuf`'s
store, Harmonia serves their narinfo and NAR through
`https://harmonia.dev.d35c.net` without a guest redeploy.

## Verification

Evaluate the key settings from the checkout:

```bash
nix eval .#nixosConfigurations.tuf.config.microvm.vms.harmonia.config.config.services.harmonia.cache.settings --json
nix eval .#nixosConfigurations.tuf.config.microvm.vms.harmonia.config.config.microvm.storeOnDisk --json
nix eval .#nixosConfigurations.hp1.config.nix.settings.extra-substituters --json
nix eval .#nixosConfigurations.hp1.config.nix.settings.extra-trusted-public-keys --json
nix eval .#nixosConfigurations.tuf.config.nix.settings.trusted-users --json
```

After deployment, verify the cache from a host that can resolve
`harmonia.dev.d35c.net`:

```bash
curl -fsS https://harmonia.dev.d35c.net/nix-cache-info
nix store ping --store https://harmonia.dev.d35c.net
```

Expected: the exact name resolves to `192.168.10.26`, Caddy presents a
certificate valid for `harmonia.dev.d35c.net`, plain HTTP redirects to HTTPS,
TCP 5000 is not reachable from the LAN, and a cached store path has a narinfo
signature verifiable with the cache public key in the site plan.

## Scope

The cache is LAN-reachable over HTTPS and protected by the site's TLS setup, but
it has no authentication at the HTTP layer. It serves only `tuf`'s existing
store read-only; building inside the guest, accepting pushes at the cache, public
WAN exposure, and automatic garbage-collection pinning are out of scope.
