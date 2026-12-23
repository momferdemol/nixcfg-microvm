# Secrets with agenix

The repository keeps secrets encrypted at rest with agenix. Encrypted `.age`
files live in `nix/secrets/`, so cleartext values never enter the repository or
the Nix store. At activation, agenix decrypts each secret on the target host or
guest into `/run/agenix/` on a tmpfs mount with the declared owner and mode.
Consumers read that decrypted path instead of embedding the value in their
configuration.

## Files and responsibilities

- `nix/secrets/agenix-rules.nix` maps each encrypted file to its recipient
  public keys. It is read by the agenix CLI only and is not imported by the
  NixOS configuration.
- `nix/secrets/*.age` are the age-encrypted secret files. Each file can be
  updated or decrypted only with a private key matching one of its recipients.
- `nix/lib/keys.nix` holds the administrative SSH public keys. They are included
  as recipients so administrators can encrypt and rekey secrets without waiting
  for a guest to be running.
- A host or guest module that needs a secret enables the agenix module, declares
  `age.secrets."<name>"` with the encrypted `file`, decrypting identity,
  `mode`, and `owner`, and points the consuming service at
  `config.age.secrets."<name>".path`. The existing secret files cover a dotenv
  credential consumed as an environment file (`route53.env.age`), a password
  file consumed by a service user (`freshrss-password.age`), and the binary
  cache signing key consumed by Harmonia (`harmonia-signing-key.age`).

Agenix reads the secret file from the Nix store, which is public, but the value
is ciphertext there. The decrypted value is created at activation on the target
by a key that stays on that target, so neither the repository nor a built
system closure contains the cleartext.

## Recipients and persistent identity

Agenix encryption is recipient-based. Two kinds of public key appear in the
rules:

- administrative keys from `nix/lib/keys.nix`, used to create, edit, and rekey
  secrets from a workstation;
- workload SSH host keys, used by hosts or guests to decrypt the secrets they
  consume.

A guest's identity is its SSH host key on the persistent `/var` volume. The key
is generated on first boot and survives rebuilds and restarts, so the guest can
keep decrypting the same secret across deployments. A host or guest is only
listed on the secrets it actually needs.

The current recipient lists in `nix/secrets/agenix-rules.nix` are:

- `route53.env.age`: administrative keys plus hp1 proxy, hp2 proxy, tuf
  Forgejo, and tuf Harmonia (the Harmonia host key is added during its
  first-boot bootstrap).
- `harmonia-signing-key.age`: administrative keys plus tuf Harmonia (the
  Harmonia host key is added during its first-boot bootstrap).
- `freshrss-password.age`: administrative keys plus hp1 FreshRSS.

The Harmonia guest consumes both shared secrets with its persistent
`/var/lib/ssh/ssh_host_ed25519_key`. Both `route53.env.age` and
`harmonia-signing-key.age` must include the Harmonia guest recipient before
Caddy and Harmonia can decrypt their files.

## Bootstrapping a guest secret

A new guest does not have a host key until its first boot, so its public key
cannot be known when the secret is first encrypted. A fresh deployment is
therefore a two-stage bootstrap:

1. Deploy the guest without the secret wiring, or with the baseline guest only,
   so it boots and creates its SSH host key.
2. Collect `/var/lib/ssh/ssh_host_ed25519_key.pub` from the guest and add it to
   the matching entry in `nix/secrets/agenix-rules.nix`, keeping the
   administrative keys as recipients.
3. Create the encrypted secret from `nix/secrets/`. Running the command in that
   directory lets agenix find `agenix-rules.nix` automatically. Piped input
   replaces the file without an interactive editor:

   ```bash
   cd nix/secrets
   printf '%s\n' '<secret-value>' |
     nix run github:ryantm/agenix -- -e <name>.age
   ```

   To edit interactively instead:

   ```bash
   cd nix/secrets
   nix run github:ryantm/agenix -- -e <name>.age -i ~/.ssh/id_ed25519
   ```

4. Restore the secret wiring, redeploy the host or guest, and verify the
   decrypted file is present under `/run/agenix/` with the declared owner and
   mode and that the consuming service is healthy.

A guest that consumes more than one secret uses the same bootstrap for all of
them. The Harmonia cache guest declares both `route53.env` and
`harmonia-signing-key`; its single host key must be added as a recipient to
both `route53.env.age` and `harmonia-signing-key.age` before rekeying the
shared Route53 file and creating the signing-key file. See
[`docs/guest/harmonia-guest.md`](../guest/harmonia-guest.md) for the two-secret
procedure.

## Rotation and rekeying

Recipient changes and value changes both require re-encrypting the affected
`.age` files:

```bash
cd nix/secrets
nix run github:ryantm/agenix -- -r -i ~/.ssh/id_ed25519
```

`-i` points at the administrative private key corresponding to the key in
`nix/lib/keys.nix` when it is not in the default location. After changing a
rule or secret, redeploy the affected hosts or guests so activation decrypts the
new ciphertext. Restart a service if its running process still holds the old
value.

To rotate only one secret's value, re-encrypt that file with `-e <name>.age` as
in the bootstrap procedure, redeploy, verify the consumer works, and then retire
the old credential wherever it was issued. If a value may have leaked, rotate
it immediately; every host or guest decrypting that file receives the same new
value.

To add or remove a recipient, update `nix/secrets/agenix-rules.nix`, run the
rekey command, and redeploy every target. Remove an old recipient public key
only after confirming the new ciphertext decrypts on all remaining targets.
Adding the Harmonia guest key affects both `route53.env.age` and
`harmonia-signing-key.age`; redeploy the proxy hosts as well as `tuf` when the
shared Route53 ciphertext changes.

## Volume-loss recovery

A guest's persistent `/var` volume carries its SSH host key and therefore its
decryption identity. If that volume is lost or replaced, the guest generates a
new key on its next boot and cannot decrypt files encrypted only to the old key.

To recover:

1. Boot the guest and read its new public key from
   `/var/lib/ssh/ssh_host_ed25519_key.pub`.
2. Replace the lost guest's old public key in `nix/secrets/agenix-rules.nix`
   with the new one in every secret the guest consumes (for Harmonia, both
   `route53.env.age` and `harmonia-signing-key.age`).
3. Rekey the affected secret files from `nix/secrets/` with the administrative
   private key, or re-encrypt them with the new value.
4. Redeploy the affected host and verify the secrets decrypt and the consuming
   services are active.

Other state on the lost `/var` volume is gone as well and must be recreated by
the guest's services; persisted secrets outside the `/var` volume are not
covered by this recovery.

## Scope

The repository stores only ciphertext and recipient rules. Administrative
private keys, cleartext secret values, and credentials issued by external
services are kept outside the repository. Provisioning, restricting, and
revoking those external credentials is a deployment concern rather than part of
the NixOS configuration.
