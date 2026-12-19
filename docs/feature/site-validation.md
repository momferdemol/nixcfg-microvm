# Site validation

## What it provides

`nix/lib/site-validation.nix` checks the guest inventory in `nix/sites/home.nix` during
flake evaluation. It runs before host configurations or runner packages are
produced, so a bad site plan fails immediately instead of surfacing as a boot
or tap-creation failure later.

The validator enforces:

- **MAC addresses:** required for every guest, six colon-separated hexadecimal
  octets, and unique across the whole site. All guests share one L2 segment, so
  duplicate MACs are rejected even when the guests are on different hosts.
- **Guest fixed addresses:** optional dotted-quad IPv4 `address` values must be
  well-formed, unique across the site, and must not equal the site gateway, a
  host address, or the app VIP. Omitting `address` is valid and keeps the guest
  on DHCP.
- **Tap names:** the effective tap, either the explicit `tap` or the default
  `vm-<name>`, is 1 to 15 characters, uses only letters, digits, `_`, `-`, or
  `.`, is not `.` or `..`, is unique among guests on the same host, and does not
  equal the site bridge or the host uplink.
- **Guest names:** valid DNS hostname labels of 1 to 63 characters, using only
  lowercase letters, digits, and hyphens, starting and ending with an
  alphanumeric character.

## Behaviour

Validation is pure and uses only the site data; it does not evaluate guest
NixOS modules. Every violation is collected, sorted, and reported in one error:

```text
site validation failed:
  - 02:00:00:00:11:0f: duplicate MAC for hp1/a, hp1/b
  - hp1/a: tap "vm-paperless-ngx" is 16 characters (maximum 15)
```

The same tap name may be used on different hosts because each host has its own
bridge. The default `vm-<name>` is validated even when the site entry omits
`tap`, because that is the interface the host actually creates.

## Scope

The validator only checks guest identity and optional fixed addresses in the
site plan. It does not enforce vCPU, memory, or disk budgets, manage router
DHCP settings, derive host definitions, validate guest modules, or change
runtime networking. A resource budget or admission-control check would be a
separate capability.
