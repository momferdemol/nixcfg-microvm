# Tasks

## 1. Validation logic

- [x] 1.1 Create `lib/site-validation.nix` with a pure `validateSite` function that enforces the MAC, effective-tap, and guest-name rules and throws one sorted, aggregated message; verify with `nix-instantiate --parse lib/site-validation.nix`.
- [x] 1.2 Add negative fixture checks with `nix eval --impure --expr` for missing, malformed, and duplicate MACs; over-long, invalid-character, and duplicate taps; bridge/uplink collisions; and invalid, over-long, or hyphen-edged guest names; verify every invalid fixture throws and a valid fixture returns the site.
- [x] 1.3 Wire the validator into the single `site` binding in `flake.nix` so host configurations and runner packages fail before building; verify `nix eval .#nixosConfigurations.hp1.config.networking.hostName` succeeds with the current site. hp2 is not evaluated because its hardware file is the documented placeholder that intentionally throws.
- [x] 1.4 Verify the valid site still produces the existing runner with `nix build .#hp1-jellyfin-runner --no-link`.

## 2. Documentation

- [x] 2.1 Add `docs/feature/site-validation.md` and a README feature link describing the enforced rules and the fail-fast behavior; verify both links resolve.
- [x] 2.2 Update `guests/README.md` to state the enforced MAC, tap, and hostname rules; verify the documented rules match the validator's behavior.

## 3. Integration verification

- [x] 3.1 Run `openspec validate add-site-validation --strict` and confirm the change validates.
- [x] 3.2 Confirm an invalid synthetic plan fails before build outputs are produced by running the negative fixtures from 1.2 through `nix eval` and observing the aggregated error rather than a partial host or runner build.

## Workflow follow-up

- Archive the change after review with `/opsx-archive`.
