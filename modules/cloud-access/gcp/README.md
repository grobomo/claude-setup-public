# cloud-access/gcp

Gives Claude read-only access to one GCP project by X.509 workload identity federation:
the server's client certificate maps to a service account that has only `roles/browser`
(resource tree). The script only prints `gcloud` commands; it never runs them and never
reads a key or certificate (#1362). Full guide: wiki/howto/gcp-read-only-access.md.

## Files

- `gcp-cloud-access.conf.example`: copy to `~/.config/claude-setup/gcp-cloud-access.conf`
  (or point `GCP_CLOUD_ACCESS_CONFIG` at another file) and fill in. Never commit the real one.
- `render-gcp-cloud-access.sh`: reads the config as plain text (never sourced), checks
  every value, and prints the steps: service account, role, pool, trust store, X.509
  provider, impersonation binding, credential config, tests, and revoke.

## What it expects (names only)

Config keys, all required: `GCP_PROJECT_ID`, `GCP_PROJECT_NUMBER`, `POOL_ID`, `PROVIDER_ID`,
`SERVICE_ACCOUNT_ID`, `CERT_SUBJECT_CN`, `TRUST_ANCHOR_PEM` (path to the CA certificate,
public part only). Optional: `CLIENT_CERT_PATH`, `CLIENT_KEY_PATH` (paths only; the script
does not open them). No key material goes in the config.

## First steps

1. `mkdir -p ~/.config/claude-setup` and copy the example there, then edit the placeholders.
2. `bash render-gcp-cloud-access.sh`
3. Expect: numbered steps `0.` to `7.` of `gcloud` commands, starting with a check that
   the CLI has `--credential-cert-path`. A bad or missing value prints
   `render-gcp-cloud-access: ...` and exits 2.
4. Read the steps, then run them yourself, in order.

Test: `bash tests/test_cloud_access_gcp.sh`.
