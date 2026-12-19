# Proposal

## Why

The repository root mixes the flake interface, the Nix configuration tree, and documentation/OpenSpec material. Putting the configuration sources under one `nix/` directory makes the repository boundary clearer while keeping the root flake commands and deployment behavior unchanged.

## What Changes

- Move `sites/`, `lib/`, `hosts/`, `modules/`, `guests/`, `roles/`, and `secrets/` into `nix/`, including the READMEs stored inside those directories.
- Keep `flake.nix` and `flake.lock` at the repository root. Update only the root flake's local paths to reference `./nix/sites/home.nix`, `./nix/lib/site-validation.nix`, and `./nix/hosts/${nodeName}`.
- Preserve relative imports within the moved tree, existing flake output names such as `.#hp1` and `.#hp1-jellyfin-runner`, and the build/switch workflows using `.#` from the repository root.
- Update the root README, feature and explainer docs, and directory READMEs to reflect the new paths and the `nix/secrets/` agenix working directory.
- Leave archived OpenSpec change records unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This is a repository-layout and documentation refactor with no behavior change, so no spec-level requirements change. The change declares `skip_specs: true`.

## Impact

- Affects the repository layout of the Nix configuration sources, the root `flake.nix` local import paths, and documentation path references.
- No new flake inputs or dependencies are introduced.
- Host configurations, guest runners, flake output names, and deployment commands remain behaviorally equivalent.
