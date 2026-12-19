# Secrets

This directory holds the Route53 DNS-01 credential used by Caddy on both proxy
guests. No cleartext credential is committed to the repository or placed in the
Nix store.

## Files

- `nix/secrets/agenix-rules.nix` — agenix recipient rules. It is used only by the
  agenix CLI, not imported by the NixOS configuration.
- `nix/secrets/route53.env.age` — age-encrypted dotenv file containing
  `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, and `AWS_REGION=eu-west-1`. The
  committed file currently contains clearly marked placeholder values that must
  be replaced with deployment-supplied credentials before final deployment.
- `nix/secrets/freshrss-password.age` — age-encrypted FreshRSS password for the
  default `freshrss` user, encrypted to the administrative key and the FreshRSS
  guest's SSH host public key in `nix/secrets/agenix-rules.nix`.
- `nix/lib/keys.nix` — administrative SSH public keys; the first key is the
  initial recipient in `nix/secrets/agenix-rules.nix`.
- `nix/guests/proxy/default.nix` — declares `age.secrets."route53.env"` from
  `../../secrets/route53.env.age` with identity
  `/var/lib/ssh/ssh_host_ed25519_key`, mode `0400`, owner `root`, and points
  `services.caddy.environmentFile` at the decrypted
  `/run/agenix/route53.env`.
- `nix/guests/freshrss/default.nix` — declares
  `age.secrets."freshrss-password"` from `../../secrets/freshrss-password.age`
  with identity `/var/lib/ssh/ssh_host_ed25519_key`, mode `0400`, owner
  `freshrss`, and points `services.freshrss.passwordFile` at the decrypted
  `/run/agenix/freshrss-password`.

Agenix decrypts the file at activation into `/run/agenix/route53.env` on the
tmpfs secrets mount. Systemd reads the environment file as the service manager
and passes the variables to Caddy, so the file stays readable only by root in
the proxy service context.

## Two-stage host-key bootstrap

The proxy guests generate their SSH host keys on first boot on the persistent
`/var` volume, so their public keys do not exist when the repository is first
deployed. Bootstrap in two stages:

1. **Stage 1 — boot without secret wiring.** Deploy a temporary revision of
   `nix/guests/proxy/default.nix` that removes the `age.secrets."route53.env"`
   entry and the `services.caddy.environmentFile` line. This lets both proxy
   guests boot without needing a secret they cannot yet decrypt. Confirm
   `microvm@proxy` is active on hp1 and hp2 and that the guests have their
   fixed `192.168.10.18` and `192.168.10.19` addresses without a DHCP lease.
2. **Collect host public keys.** On each proxy guest (console or SSH), read
   `/var/lib/ssh/ssh_host_ed25519_key.pub`. Keep the key in one-line
   `ssh-ed25519 ...` form.
3. **Stage 2 — add recipients and encrypt.** Add both proxy public keys to
   `nix/secrets/agenix-rules.nix`, keeping the administrative key from
   `nix/lib/keys.nix` as a recipient. Replace the placeholder contents of
   `nix/secrets/route53.env.age` with the deployment-supplied values:

   ```bash
   cd nix/secrets
   printf '%s\n' \
     'AWS_ACCESS_KEY_ID=<real-access-key-id>' \
     'AWS_SECRET_ACCESS_KEY=<real-secret-access-key>' \
     'AWS_REGION=eu-west-1' |
     nix run github:ryantm/agenix -- -e route53.env.age
   ```

   Running the command from `nix/secrets/` lets agenix find
   `nix/secrets/agenix-rules.nix` automatically. Piped input replaces the file
   without needing a decryption key. To use an editor instead:

   ```bash
   cd nix/secrets
   nix run github:ryantm/agenix -- -e route53.env.age -i ~/.ssh/id_ed25519
   ```

4. **Restore and redeploy.** Restore the agenix secret and
   `services.caddy.environmentFile` wiring in `nix/guests/proxy/default.nix` and
   redeploy both hosts. On both guests verify the decrypted file is root-only:
   `ls -l /run/agenix/route53.env` (mode `-r--------`, owner root) and
   `systemctl status caddy`. Caddy can now complete ACME DNS-01 using the
   Route53 credential.

## Restricted Route53 IAM policy

Create the IAM user and policy in AWS outside this repository. Replace
`<HOSTED_ZONE_ID>` with the existing `d35c.net` hosted zone ID. This matches
the least-privilege example documented by
`github.com/caddy-dns/route53` v1.6.3:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Action": [
        "route53:ListHostedZonesByName",
        "route53:ListHostedZones"
      ],
      "Effect": "Allow",
      "Resource": "*"
    },
    {
      "Action": "route53:ListResourceRecordSets",
      "Effect": "Allow",
      "Resource": "arn:aws:route53:::hostedzone/<HOSTED_ZONE_ID>"
    },
    {
      "Action": "route53:GetChange",
      "Effect": "Allow",
      "Resource": "arn:aws:route53:::change/*"
    },
    {
      "Action": "route53:ChangeResourceRecordSets",
      "Condition": {
        "ForAllValues:StringEquals": {
          "route53:ChangeResourceRecordSetsRecordTypes": "TXT"
        },
        "ForAllValues:StringLike": {
          "route53:ChangeResourceRecordSetsNormalizedRecordNames": "_acme-challenge.*"
        }
      },
      "Effect": "Allow",
      "Resource": "arn:aws:route53:::hostedzone/<HOSTED_ZONE_ID>"
    }
  ]
}
```

`ListHostedZones` and `ListHostedZonesByName` need `*` because the provider can
discover the zone; record reads list only that hosted zone, change status is
checked on `change/*`, and record changes are limited to TXT records matching
`_acme-challenge.*` in the zone. No permissions for other AWS services or other
hosted zones are granted. The setup does not require an `AWS_HOSTED_ZONE_ID`
variable because the provider discovers the hosted zone with those list
permissions. Store the access key ID and secret only in the encrypted
`nix/secrets/route53.env.age`, with `AWS_REGION=eu-west-1`.

## FreshRSS password secret

`nix/secrets/freshrss-password.age` holds only the FreshRSS default user's
password (its username `freshrss` is non-secret configuration in the guest
definition). FreshRSS requires at least 7 characters. Its recipients are the
administrative keys plus the FreshRSS guest's SSH host public key from
`/var/lib/ssh/ssh_host_ed25519_key.pub`.

The guest host key is created on first boot on the persistent `/var` volume, so
the initial deployment is two-stage:

1. Boot the FreshRSS guest once without the secret wiring (or with a baseline
   guest definition), then collect `/var/lib/ssh/ssh_host_ed25519_key.pub` from
   the guest.
2. Add the public key to `nix/secrets/agenix-rules.nix`, create the encrypted
   password file from `nix/secrets/`, and enable the full guest configuration:

   ```bash
   cd nix/secrets
   printf '%s\n' '<freshrss-password>' |
     nix run github:ryantm/agenix -- -e freshrss-password.age
   ```

3. Redeploy `hp1` and verify `ls -l /run/agenix/freshrss-password` shows mode
   `-r--------`, owner `freshrss`, and that `freshrss-config.service` succeeds.

To rotate the password, repeat the `printf ... | nix run ... -e` command with
the new value, redeploy `hp1`, and restart the guest if `freshrss-config` does
not rerun. If the guest `/var` volume is replaced, collect its new public key,
update the recipient in `agenix-rules.nix`, re-encrypt the secret, and redeploy.

## Rekeying and rotation

Recipient changes and credential replacement both re-encrypt
`nix/secrets/route53.env.age` from `nix/secrets/`:

```bash
cd nix/secrets
nix run github:ryantm/agenix -- -r -i ~/.ssh/id_ed25519
```

`-i` points at the administrative private key corresponding to the key in
`nix/lib/keys.nix` if it is not in the default location. After any rule or secret
change, redeploy both hosts so activation decrypts the new ciphertext, then
restart Caddy on each proxy if its running process still holds the old
environment:

```bash
systemctl restart caddy
```

To rotate the Route53 IAM credential:

1. Create a new access key for the restricted IAM user in AWS (or create a new
   user with the same policy).
2. Replace the existing encrypted secret with the new values from `nix/secrets/`:

   ```bash
   cd nix/secrets
   printf '%s\n' \
     'AWS_ACCESS_KEY_ID=<new-access-key-id>' \
     'AWS_SECRET_ACCESS_KEY=<new-secret-access-key>' \
     'AWS_REGION=eu-west-1' |
     nix run github:ryantm/agenix -- -e route53.env.age
   ```

3. Redeploy both hosts, restart Caddy on both proxies, verify certificate
   issuance/renewal still works, and only then deactivate and delete the old
   access key in AWS.
4. If a credential may have leaked, rotate immediately, then re-encrypt and
   redeploy; both proxy guests share the same credential.

To rotate a guest identity or add/remove recipients, update the recipients in
`nix/secrets/agenix-rules.nix` and run the rekey command above. For a new proxy
guest host key, collect `/var/lib/ssh/ssh_host_ed25519_key.pub`, add it to
`nix/secrets/agenix-rules.nix`, rekey, and redeploy. Remove old recipient keys only
after confirming the new ciphertext decrypts on every intended guest.

## Volume-loss recovery

The proxy guest's identity is its persistent `/var` volume. If that volume is
lost or replaced, the guest generates a new SSH host key on its next boot and
can no longer decrypt the existing `nix/secrets/route53.env.age`.

Recovery:

1. Boot the guest and read its new public key from
   `/var/lib/ssh/ssh_host_ed25519_key.pub`.
2. Replace the lost guest's old public key in `nix/secrets/agenix-rules.nix` with
   the new one.
3. Rekey `nix/secrets/route53.env.age` from `nix/secrets/` using the administrative
   private key (`nix run github:ryantm/agenix -- -r -i ~/.ssh/id_ed25519`), or
   replace it with piped input as in the rotation procedure.
4. Redeploy the affected host and verify `/run/agenix/route53.env` decrypts,
   Caddy is active, and the guest can issue its wildcard certificate again.
   Certificate and ACME account state under `/var` were lost with the volume;
   Caddy recreates them automatically. No cleartext backup is required.
