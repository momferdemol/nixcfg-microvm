# Version identity, channels, and substituters

A flake-deployed NixOS system gets its software from the locked nixpkgs
revision, not from a release channel. That makes the channel commands quiet and
gives hosts and guests version labels that can look different even when they
come from the same nixpkgs revision. See
[flake evaluation and deployment model](flake-evaluation.md) for how the lock
selects inputs, and [installing a host](installing-a-host.md) for the switch
workflow that consumes them.

## No channels is the expected state

`nix-channel --list` is empty because channels only populate the classic
`<nixpkgs>` path used by imperative commands. A rebuild with `--flake` resolves
inputs from `flake.nix` and `flake.lock` and never consults a channel. Adding a
channel would not change what this repository deploys.

The practical consequence is that commands which do consult channels or the
flake registry are outside the site's pin. Running `nixos-rebuild switch`
without `--flake` does not use this configuration, and an ad-hoc
`nix shell nixpkgs#...` uses the registry rather than the locked nixpkgs.
Project builds and shell commands should go through the flake.

## Three different fields

The release label, the full version string, and the state version answer
different questions:

- `system.nixos.release` is the release cycle name from nixpkgs, such as
  `26.11` or `27.05`.
- `system.nixos.version` is the full build label, combining the release, the
  nixpkgs date, and the commit when that metadata is available, such as
  `27.05.20261127.78cc855`. Without commit metadata it falls back to
  `<release>pre-git`.
- `system.stateVersion` is the compatibility marker for stateful data, not a
  report of the running release; its per-system rule is described in
  [flake evaluation and deployment model](flake-evaluation.md#why-the-state-version-is-per-host).

On a running host, `nixos-version` reads the active generation's version label.
To see what the repository would build next, evaluate the same fields from the
checkout:

```bash
nix eval --raw .#nixosConfigurations.hp1.config.system.nixos.release
nix eval --raw .#nixosConfigurations.hp1.config.system.nixos.version
nix eval --raw .#nixosConfigurations.hp1.config.system.nixos.revision
nix eval --raw .#nixosConfigurations.hp1.config.system.stateVersion
```

If the host's `nixos-version` and the evaluated value differ, the host has not
been switched to the current lock yet; the generation and rollback model is
covered in
[flake evaluation and deployment model](flake-evaluation.md#generations-and-rollback).

## Why unstable reports a release that is not published

The flake input follows `nixos-unstable`, and the lock pins a commit from that
branch. After a stable branch such as `26.11` is cut, the unstable branch
advances its internal release label to the next cycle, currently `27.05`
(Axolotl), even though nixos.org still lists `26.11` as the latest published
release. A host reporting `27.05` therefore means it is on the unstable
development cycle for the next release, not that it runs a published 27.05
image.

To follow the published stable release instead, change the nixpkgs input to
that release branch and update the lock. The host and guest state versions do
not change when the input branch changes; they remain tied to the release each
system was originally installed at.

## Why host and guest version strings differ

Hosts and guests in this repository build from the same locked nixpkgs, so both
evaluate to release `27.05`. Their version labels still differ:

- the host is evaluated through the flake input and reports the full label with
  revision, `27.05.20261127.78cc855`;
- the guest is evaluated by `microvm.nix` through `eval-config.nix` from the
  host's `pkgs.path`, which is a plain store path. Without `.git` or
  `.git-revision` metadata in that path, nixpkgs cannot recover the commit and
  reports `27.05pre-git` with a null revision.

That difference is provenance text only; the guest uses the same nixpkgs source
as its host. The guest lifecycle that builds and replaces guest closures is
described in [the guest model](guest-model.md) and
[guest definitions](guest-definitions.md).

A guest that reports a different release through `nixos-version` is not
explained by the label fallback. It is either showing `stateVersion` instead of
`nixos-version`, or it is booting a stale closure. Compare
`readlink /run/current-system` and `cat /run/current-system/nixos-version`
inside the guest with the guest toplevel evaluated from the current checkout;
then redeploy the host and restart the guest if they differ.

## Where substituters are configured

The site declares its private Harmonia cache in `site.cache` in
`nix/sites/home.nix`:

- URL: `https://harmonia.dev.d35c.net`
- public key: `harmonia.dev.d35c.net-1:CaPXbneCMirFYcHYHrscK9Xdwkwf+vd1BYkijP/WoD8=`

`nix/modules/host/base.nix` applies those values to every host with
`nix.settings.extra-substituters` and
`nix.settings.extra-trusted-public-keys`. The `extra-*` settings append to the
NixOS defaults, so each host retains `https://cache.nixos.org/` and its public
key while adding the site cache. Binary cache settings therefore come from the
normal layers:

- Nix/NixOS defaults, which include `https://cache.nixos.org/` and its public
  key;
- the site `site.cache` entry applied through `nix.settings.extra-*` on all
  three hosts;
- the system `/etc/nix/nix.conf`, generated by NixOS from `nix.settings`;
- user configuration under `~/.config/nix/nix.conf` or `$NIX_CONFIG`, and
  command-line options such as `--option substituters ...`.

Inspect the effective values on a host with:

```bash
cat /etc/nix/nix.conf
nix config show | grep -E 'substituters|trusted-public-keys'
```

Substituters affect where a build machine downloads prebuilt outputs; they do
not change the locked nixpkgs revision. Flake inputs are fetched from their
source such as GitHub, and a cache cannot substitute a different derivation for
the one the pinned input describes.

## Uploading packages to the site cache

The cache is backed by `tuf`'s host store. `nix/hosts/tuf/default.nix` sets
`nix.settings.trusted-users = [ "root" "operator" ]`, and no other host adds
`operator`, so a workstation can copy built closures into `tuf` over the Nix
SSH daemon protocol as `operator` without root SSH:

```bash
nix copy --to ssh-ng://operator@tuf /run/current-system
```

Replace `/run/current-system` with the installable or store path to upload. The
copy uses the existing administrative SSH identity for `operator`; `operator`
is trusted on `tuf` so the daemon accepts the upload. Once copied, Harmonia
serves the closure's narinfo and NAR through
`https://harmonia.dev.d35c.net` without redeploying the guest. Other hosts
configured with `site.cache` can then substitute those paths. Uploading or
serving an unsigned or untrusted cache response is rejected by Nix because the
cache public key must match `extra-trusted-public-keys`.

Garbage collection on `tuf` remains manual (`nix.gc.automatic` is false), and
this change adds no automatic cache retention or GC roots.
