# How to give the server read-only GCP access (X.509 federation) (#1362)

Plan: [cloud credentials](../plans/cloud-credentials.md), phase 3a (#1161, #1158). Decision: [0106](../decisions/0106-cloud-credentials-cert-short-sessions.md). This page is the owner's offline part: nothing here has been run against GCP. The host side (helper user, cert install, expiry alarm) is #1359.

## What you get

The server signs in with a certificate from our own CA (no service-account key on disk). Google's Security Token Service (STS) trusts that CA through a workload identity pool and an X.509 provider; the one certificate subject allowed in impersonates one service account that has only `roles/browser`.

## Prepare

1. Make the config (never committed): copy `modules/cloud-access/gcp/gcp-cloud-access.conf.example` to `~/.config/claude-setup/gcp-cloud-access.conf` and fill in project id, project number, pool, provider, service account name, the leaf certificate CN and the path to the CA certificate (public part only). The CA key never goes on the server.
2. Run `bash modules/cloud-access/gcp/render-gcp-cloud-access.sh`. It prints the exact gcloud steps and runs nothing. It refuses a missing config, a symlinked config or directory, and values with shell characters.
3. Run the printed steps 0 to 7 in your own shell, in order. Step 0 checks that your gcloud knows `--credential-cert-path`: Google gives no minimum version for it, so the check is the test.

## The role: roles/browser, and why not roles/viewer

`roles/browser` has 6 permissions: `resourcemanager.folders.get/list`, `organizations.get`, `projects.get`, `projects.getIamPolicy`, `projects.list`. Google: "read-only access to navigate a project's hierarchy ... does not allow viewing resources inside the project" (https://docs.cloud.google.com/iam/docs/roles-permissions/browser.md.txt).

Check of `roles/viewer` (checked 2026-12-18): Google describes it as "read-only actions that don't affect state" over existing resources and data, and warns that basic roles are "highly permissive" (https://docs.cloud.google.com/iam/docs/roles-overview). On the Secret Manager page `roles/viewer` is NOT listed for `secretmanager.versions.access` (the payload read; only admin, owner, secretAccessor are), but it is listed for `versions.get` and `versions.list` (metadata) (https://docs.cloud.google.com/iam/docs/roles-permissions/secretmanager). I could not confirm storage object reads: the Cloud Storage page was too long to read to the `storage.objects.*` rows. So the answer is: viewer does not read secret payloads, but it reads the metadata of everything and storage is unchecked. Result: stay on `roles/browser`; widen only on a later card with the storage rows checked.

## Token lifetime

- The service-account token lasts 1 h by default (max 12 h, needs an org policy) and cannot be revoked. The script asks for 3600 s explicitly.
- STS token lifetime is not documented; do not rely on a number.
- A leaf certificate valid over 390 days stops working after 390 days; we use 90.

## Tests (plan phase 3), run as the federated identity

1. `gcloud auth login --cred-file=gcp-cred-config.json`, then `gcloud projects list`: lists the project.
2. A denied write: `gcloud iam service-accounts create probe-denied --project=PROJECT`: must say PERMISSION_DENIED.
3. Audit log: `gcloud logging read 'protoPayload.authenticationInfo.principalEmail="SA_EMAIL"' --project=PROJECT --limit=5` shows the denied write (Admin Activity is on). Reads such as `projects list` appear only if Data Access logs are on (off by default, they cost money).
4. A wrong-CA, expired or other-CN certificate must be refused by STS.

## Revoke

1. Disable the provider (`providers update-x509 ... --disabled`) and remove both bindings (the printed revoke block). New sign-ins fail at once.
2. Wait 1 h: tokens already issued cannot be revoked. Then delete the provider if you are done.
3. Rotate the leaf certificate and read the audit log for the exposed window.

## Install facts (record only, not installed)

- Package `google-cloud-cli` from repo `cloud-sdk-el10-x86_64` (`https://packages.cloud.google.com/yum/repos/cloud-sdk-el10-x86_64`); needs `libxcrypt-compat` first.
- The docs disagree on the key: the el10 repo line uses `.../yum/doc/rpm-package-key-v10.gpg`, the el9 one `.../rpm-package-key.gpg`. Google's page gives no fingerprint. Before installing, download both, print the fingerprints (`gpg --show-keys`), and pin the one the el10 packages are signed with (`rpm -qp --qf '%{SIGPGP:pgpsig}' PKG`). Vet it as a dependency first (rule 6); see [dependencies](../inventory/dependencies.md).
