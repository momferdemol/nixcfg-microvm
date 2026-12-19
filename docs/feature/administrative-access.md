# Key-only administrative access

## What it provides

One public key list in `nix/lib/keys.nix` grants administrative access across the
site.

- Hosts expose an `operator` user in `wheel`, with passwordless sudo and
  key-only SSH.
- Guests expose root over SSH with key-only login.
- Host and guest SSH daemons refuse password and keyboard-interactive
  authentication; hosts also refuse direct root login.

## Behaviour

The same key list is imported by the host baseline and the guest baseline, so
access is managed in one place. Guests keep their SSH host key on the
persistent `/var` volume, so rebuilding or restarting a guest does not change
its identity.

## Scope

The repository contains public key material only. No password, private key, or
secret is stored here. The model has a single administrative key set; it does
not separate keys per host, guest, or role.
