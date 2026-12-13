# Flake evaluation and deployment model

The repository is a flake because the site needs pinned inputs, reproducible
host systems, and a single place from which both hosts and guests are derived.

## Pinned inputs

`flake.lock` pins nixpkgs and microvm.nix. A rebuild on another machine, or
months later, uses the same revisions unless the lock file is updated
deliberately. The site plan and modules are local files, so the only external
moving parts are the two inputs.

## One plan, many outputs

`flake.nix` reads the site plan once and produces two kinds of output:

- `nixosConfigurations` for the hosts, each built with the shared host modules
  and the node's own directory;
- `packages` for guest runners, generated from each node's guest inventory.

Host configurations and guest runners therefore share the same site data. A
change to the plan reaches both, and a guest runner cannot embed a different
gateway or bridge from the host that runs it.

## Special arguments

The site plan and the node name are passed to host modules as `specialArgs`.
This keeps the modules free of relative imports of the plan and makes the node
name available to modules such as the hostname and bridge configuration. Guest
evaluation receives a narrower set: the site, the guest entry, and the tap
name. The guest module sees only what the host chooses to supply.

## Pure evaluation and git

A flake evaluation in a git checkout only sees tracked files. Staging a change
is therefore part of making it visible to Nix, and an untracked module can
appear to be ignored. A path flake bypasses the git filter, which is useful for
a plain copy of the repository that is not a git checkout.

## Generations and rollback

Each host switch creates a new system generation, and systemd-boot keeps a
bounded number of previous generations. This is the recovery model for a bad
network change: the previous generation still boots and still has the old
configuration. Guest volumes live outside generations, so a rollback reuses the
same persistent `/var` volume rather than recreating it.

## Why the state version is per host

`system.stateVersion` records the release a host was installed at. It is not a
current-version marker and is not bumped on updates. Keeping it in each host
directory makes that distinction explicit and prevents a shared module from
silently changing the value for every host.
