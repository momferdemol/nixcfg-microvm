# Design

## Context

The Nix configuration tree is currently rooted at the repository root: `sites/`, `lib/`, `hosts/`, `modules/`, `guests/`, `roles/`, and `secrets/`. Those directories reference each other with relative imports such as `../../modules/host`, `../../lib/keys.nix`, and `../../secrets/route53.env.age`. `flake.nix` is the entry point at the repository root and references three of those paths directly.

The repository also contains documentation and OpenSpec material at the root. See `proposal.md` - Why for the motivation to separate the configuration tree from that material.

## Goals / Non-Goals

**Goals:**

- Keep the repository root as the flake entry point, so existing `.#` outputs and deployment commands remain valid.
- Place all Nix configuration sources, including agenix rules and encrypted secrets, under `nix/`.
- Keep relative imports within the moved tree unchanged.
- Update documentation and operational paths so every reference points at the new location.

**Non-Goals:**

- Changing host, guest, site, validation, or secret-handling behavior.
- Refactoring Nix modules, flake inputs, or `flake.lock`.
- Moving `docs/`, `openspec/`, `.opencode/`, or the root `README.md` into `nix/`.
- Updating historical records under `openspec/changes/archive/`.

## Decisions

### Keep the flake at the repository root

`flake.nix` and `flake.lock` stay at the root. This preserves `nix build .#hp1`, `nix build .#hp1-jellyfin-runner`, and `nixos-rebuild --flake .#hp1`, and keeps flake discovery and lock handling in the standard location.

Alternative considered: move the flake into `nix/` and invoke it as `./nix#hp1`. That separates the directories more strongly but changes every build, switch, and installation command. A root wrapper around a second flake adds an extra indirection and lock/input ownership without a clear benefit.

### Move the whole configuration tree, including `secrets/`

Move `sites/`, `lib/`, `hosts/`, `modules/`, `guests/`, `roles/`, and `secrets/` together into `nix/`. Because their relative positions are preserved, all internal relative imports remain unchanged, including `secrets/agenix-rules.nix` importing `../lib/keys.nix` and `guests/proxy/default.nix` importing `../../secrets/route53.env.age`.

Alternative considered: leave `secrets/` at the root as operational data. That requires rewriting two cross-boundary imports and leaves the configuration import graph split across the boundary. Keeping secrets inside `nix/` keeps the graph cohesive; agenix is run from `nix/secrets/`.

### Keep flake logic in root `flake.nix`

The root flake remains the single flake definition, with only its local path references updated to `./nix/...`. A separate `nix/default.nix` delegation layer is unnecessary because the root flake is already the required interface and currently contains only the small host/runner wiring.

### Move directory READMEs with their directories

`hosts/<node>/README.md`, `guests/README.md`, and `secrets/README.md` move with their directories so the documentation stays next to the definitions it describes. Root and feature documentation links are updated to the new paths. Archived OpenSpec changes are left as historical records.

### Use tracked moves and verify evaluation

Use `git mv` for the directory moves so Git preserves file history, then stage the moves before running flake checks because flake evaluation in a Git checkout only sees tracked files. Update the root README and documentation path references, then verify that no pre-move path references remain outside archived changes and that host/runner outputs still evaluate.

## Risks / Trade-offs

- [Stale documentation paths or relative links] -> Update the root README, feature and explainer docs, and moved directory READMEs, then search for old paths outside archived OpenSpec records.
- [A moved file still references the old location] -> Preserve the relative layout inside `nix/`; confirm the internal relative imports remain unchanged and evaluate the flake after staging.
- [Flake evaluation ignores moved files in a Git checkout] -> Use `git mv` and stage the moves before running evaluation checks.
- [Agenix commands run from the wrong directory] -> Update the documented working directory to `nix/secrets/` and keep `agenix-rules.nix` alongside the encrypted file.
- [Hardware configuration written to the old path] -> Update the host installation command to write `nix/hosts/$NODE/hardware-configuration.nix`.

## Migration Plan

1. Move the configuration directories and their contained READMEs into `nix/`.
2. Update the three local paths in root `flake.nix`.
3. Update path references and relative documentation links in the root README, feature/explainer docs, and moved directory READMEs.
4. Stage the changes and verify flake evaluation and documentation references.

Rollback is a normal revert of the layout commit; no deployed host or guest state is changed by this repository refactor.
