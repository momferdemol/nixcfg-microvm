# Design

## Context

`sites/home.nix` is a plain Nix attribute set, not a NixOS module. `flake.nix` imports it once and passes it to every host as `specialArgs`; `modules/host/guests.nix` derives the effective tap as `guestEntry.tap or "vm-${name}"`, and `modules/guest/lan.nix` uses the guest name as `networking.hostName` and the MAC as the tap address. See `proposal.md` for motivation.

Validation must therefore work on the site data alone, before any guest NixOS module is evaluated, and it must be forced by ordinary flake evaluation rather than by an opt-in check.

## Goals / Non-Goals

**Goals:**

- Reject invalid guest identity in the site plan during flake evaluation, before hosts or runners are built.
- Report all detected problems together, naming the host, guest, and offending value.
- Keep the validation logic pure and reusable with synthetic site fixtures.
- Leave valid sites and all runtime behavior unchanged.

**Non-Goals:**

- Resource budgets or admission control for vCPU, memory, or disk.
- Deriving `hostDefs` from `site.hosts`.
- DHCP reservations, DNS records, backups, monitoring, or secrets.
- Validating NixOS module contents or guest runtime configuration.

## Decisions

### Pure validation function, not NixOS assertions

Add `lib/site-validation.nix` exporting a function that takes the Nix library and a site attribute set, returns the site unchanged when valid, and throws a formatted error when invalid.

This runs during flake evaluation and covers both `nixosConfigurations` and the generated runner packages. Per-host NixOS `assertions` were rejected: they would duplicate the rules for every host, run later, and depend on each host's module evaluation rather than on the site plan itself.

### Wire validation into the single `site` binding

`flake.nix` will bind:

```nix
rawSite = import ./sites/home.nix;
site = validateSite { lib = nixpkgs.lib; site = rawSite; };
```

Both `mkHost` and `mkRunners` consume `site`, so an invalid plan fails before host configurations or runner packages are produced. The function forces its error list before returning the site, so laziness cannot leave validation unevaluated for a guest-bearing output.

### Validation rules

The validator walks `site.hosts.<node>.guests` and collects errors:

- **MAC:** required, matching `^[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5}$`, and unique across all hosts when compared case-insensitively.
- **Effective tap:** `guestEntry.tap or "vm-${name}"`; 1 to 15 characters, matching `^[A-Za-z0-9_.-]+$`, not `.` or `..`, unique among guests on the same host, and not equal to `site.bridge` or `host.uplink`.
- **Guest name:** matching `^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$` so it is a valid DNS hostname label and a usable `networking.hostName`.

The effective tap is validated even when the site entry omits `tap`, because the default is what the host actually creates. MAC uniqueness is site-wide because all hosts share one L2 segment; tap uniqueness is per host because each host has its own bridge.

### Aggregated, deterministic errors

Each violation becomes one line such as:

```text
site validation failed:
  - hp1/jellyfin: MAC "02:00:00:00:11:01" duplicates hp2/foo
  - hp1/paperless: tap "vm-paperless-ngx" is 17 characters (maximum 15)
```

Errors are sorted before joining so the same invalid plan always produces the same message. The function throws once with the complete list rather than stopping at the first violation.

### Verification without a new test framework

The validation function is pure, so negative cases can be checked with `nix eval --impure --expr` using synthetic site attribute sets and `builtins.tryEval`. The valid repository site is checked by evaluating a host configuration and building `.#hp1-jellyfin-runner`. No test framework or `checks` output is added in this change.

## Risks / Trade-offs

- **Stricter hostname rules could reject a name that previously worked** → The current site passes; the error names the offending value and the rule. Users can rename the guest or use an explicit tap.
- **The 15-character tap limit is Linux-specific** → The repository targets NixOS/Linux microVMs, and the limit matches the kernel interface-name constraint. Explicit `tap` entries remain available for shorter names.
- **MAC validation checks syntax and uniqueness, not unicast/local-admin bits** → This is deliberate; a user may legitimately use a globally assigned MAC from a real NIC. Additional MAC policy can be added later without changing the existing rules.
- **A flake output that never touches `site` cannot be blocked by this check** → Such an output cannot build a guest either. All guest-bearing outputs in `flake.nix` consume `site`.
- **Aggregated errors can be long with many guests** → Sorting and one line per violation keeps the output predictable and lets one evaluation reveal every problem.

## Migration Plan

1. Add `lib/site-validation.nix` and wire it into `flake.nix`.
2. Update `guests/README.md` and add `docs/feature/site-validation.md`.
3. Verify the current plan evaluates, builds `.#hp1-jellyfin-runner`, and rejects synthetic invalid fixtures.
4. Roll back by removing the validation binding and the new library file; no runtime state or host configuration is involved.
