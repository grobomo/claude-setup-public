# cloud-access/azure

Gives Claude read-only (Reader) access to one Azure subscription through a service
principal that logs in with a certificate, not a secret. Nothing here runs `az`: the
script only prints the steps, and the owner runs them in their own shell (#1361).
Full guide: wiki/howto/azure-read-only-access.md.

## Files

- `azure-cloud-access.conf.example`: copy to `azure-cloud-access.conf` (untracked) and fill in.
- `render-azure-cloud-access.sh`: reads that config as plain text (never sourced), checks
  every value, and prints the `az` steps. Refuses a symlinked config or folder.

## What it expects (names only)

Config keys: `TENANT_ID` and `SUBSCRIPTION_ID` (GUIDs), `SP_NAME` (the principal's name),
`CERT_FILE` (absolute path to the PUBLIC certificate, PEM). No password, secret or private
key is ever put in the config.

## First steps

1. `cp azure-cloud-access.conf.example azure-cloud-access.conf`, then edit the placeholders.
2. `bash render-azure-cloud-access.sh azure-cloud-access.conf`
3. Expect: a block of `az login`, `az ad sp create-for-rbac ... --create-password false`
   and `az role assignment create ... --role Reader` lines. A bad value prints
   `render-azure-cloud-access: ...` and exits 1.
4. Read the steps, then run them yourself as an owner.

Test: `bash tests/test_cloud_access_azure.sh`.
