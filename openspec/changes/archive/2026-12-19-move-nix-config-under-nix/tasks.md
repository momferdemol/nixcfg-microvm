# Tasks

## 1. Relocate configuration tree

- [x] 1.1 Create `nix/` and move `sites/`, `lib/`, `hosts/`, `modules/`, `guests/`, `roles/`, and `secrets/` into it with `git mv`, including the READMEs inside those directories; verify the expected paths exist under `nix/`, the old top-level directories are gone, and `git status` reports renames.
- [x] 1.2 Update the local paths in root `flake.nix` to `./nix/sites/home.nix`, `./nix/lib/site-validation.nix`, and `./nix/hosts/${nodeName}`; verify those references are present and relative imports inside `nix/` remain unchanged.

## 2. Update documentation and operational paths

- [x] 2.1 Update root `README.md` for the new layout, moved README link, host declaration paths, key path, and hardware-generation path (`nix/hosts/$NODE/hardware-configuration.nix`), leaving `.#` flake and switch commands unchanged; verify repository paths and links resolve to files under `nix/` and no pre-move paths remain in the file.
- [x] 2.2 Update `nix/guests/README.md` and `nix/secrets/README.md` so repository-relative paths use `nix/...` and agenix commands run from `nix/secrets/`, while keeping Nix import examples and relative import paths unchanged; verify the documented paths exist and `rg` finds no `cd secrets` or unprefixed repository-relative paths in those files.
- [x] 2.3 Update path references in `docs/feature/*.md` and `docs/explainer/*.md` for the `nix/` layout, including the relative link to `nix/secrets/README.md`; verify all updated paths and links resolve and no pre-move path references remain in those directories.

## 3. Integration verification

- [x] 3.1 Stage all changes and verify `git status --short` shows the expected directory renames and documentation edits with no unintended files; then evaluate both host configurations and all declared runner outputs (using `nix flake check --no-build` or `nix eval` on the host toplevel and runner outputs) and confirm evaluation succeeds.
- [x] 3.2 Search `README.md`, `docs/`, and `nix/` for pre-move path references and confirm every remaining match is an intentional relative import or import example rather than a stale root-relative path.

## Workflow follow-up

- Archive the change after implementation and review are complete.
