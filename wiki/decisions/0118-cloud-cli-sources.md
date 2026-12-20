# 0118: cloud credential tools: sources, pins and token facts (#1261, #1158 phase 0)
<!-- Index: 0118 Cloud credential tools: sources, pins, token facts (#1261) -->

Topics: security

Status: accepted (manager decision; vetting only, nothing installed yet)

## Context
Plan [cloud-credentials](../plans/cloud-credentials.md) phase 0: vet the tools (global rule 6), refresh community opinion (rule 7) and re-check the token facts before any worker builds phases 0.5-3.

## Options and findings
AWS CLI:
- (a) `awscli2` from AlmaLinux AppStream (2.40.0-1.el10_3, `dnf list` on this server). Distro-signed, updated with the OS.
- (b) AWS's own zip installer. Extra update path, no gain.

aws_signing_helper (IAM Roles Anywhere):
- Not in any enabled repo. Source: github aws/rolesanywhere-credential-helper (AWS-owned, active, releases to 1.8.x).
- Linux binaries come with a SHA256 in the AWS docs table; only Windows and macOS builds are code-signed. No signature file for Linux.
- (a) Download the binary, check it against the docs SHA256. (b) Build from a pinned release tag with distro `golang`; the checksum then covers only our own build.

Azure CLI:
- Microsoft repo `packages.microsoft.com` for RHEL 10, signed with the 2025 key (`microsoft-2025.asc`). Red Hat's RHEL 10 guide uses the older key and has a typo (`dnf --import`); follow Microsoft's page.

Google Cloud CLI:
- Google repo `cloud-sdk-el10-x86_64`, `gpgcheck=1`; needs `libxcrypt-compat`. The docs disagree on the RHEL 10 key URL (`rpm-package-key-v10.gpg` vs `rpm-package-key.gpg`); the worker checks the current page and the key fingerprint.
- X.509 federation uses `gcloud iam workload-identity-pools providers create-x509` and `create-cred-config`. Google states no minimum version, only "latest"; the worker checks that `create-x509` exists in the installed version.

Token facts (plan principle 4):
- AWS: session length set on the Roles Anywhere profile and the role (1 h); revoke by a deny-older-than policy (unchanged).
- Azure: an access token lasts 60-90 min (some docs say 1 h) and cannot be revoked, unless the client asked for CAE with the `cp1` capability. Treat it as "valid up to 90 min".
- GCP: an impersonated service account token lasts 1 h by default (up to 12 h if asked) and cannot be revoked. The federated (STS) token lifetime is not stated in the docs found; the worker requests 1 h explicitly.

Base roles (plan design 3):
- AWS: ViewOnlyAccess is "view resources and basic metadata"; SecurityAudit reads security config; ReadOnlyAccess reads data and is out. Not yet confirmed from the policy JSON whether ViewOnlyAccess holds `ssm:GetParameter*`, `lambda:GetFunction` (returns env vars) or `s3:GetObject`.
- Azure: Reader is `*/read`, which Microsoft says excludes secrets; `listKeys` is an action, not a read. Key Vault values need a separate role.
- GCP: not checked here (search found nothing); `roles/browser` lists the resource tree only.

## Choice
- awscli2 from AppStream (a).
- aws_signing_helper: (a) download a pinned version, check the docs SHA256 in the install script, refuse on mismatch. Rebuilding from source adds a Go toolchain for no stronger trust root.
- azure-cli and google-cloud-cli from their vendor repos, gpgcheck on, keys pinned by fingerprint in the script, package versions recorded in `wiki/inventory/dependencies.md` at install.
- Roles: AWS ViewOnlyAccess plus explicit denies (secretsmanager:GetSecretValue, ssm:GetParameter*, kms:Decrypt, lambda:GetFunction, s3:GetObject) whatever the JSON says; Azure Reader; GCP roles/browser first. Each phase's worker diffs the current policy or role permission list and records what it reads.
- Plan text: Azure tokens "up to about 90 min", not "about 1 h".

## Why
Distro packages first (rule 6); vendor repos are the vendor-documented path and give signed updates. Community opinion (r/aws): long-lived certs only move the static-key problem, so certs must be short-lived and issued automatically, and trust-anchor expiry needs a plan; this is already phase 0.5 (cert lifecycle, expiry alarm). Roles Anywhere is preferred over SSM hybrid activations for cost. r/AZURE: a service principal with a cert, not a user-assigned managed identity, because Conditional Access applies to service principals and anyone with subscription rights can add federated credentials to a managed identity; so the Azure app sits where Claude's role cannot change it. r/googlecloud had no firsthand X.509 reports (thin evidence).

Installs are still a user-approved step (gsu), per phase.

## Sources
- [AWS: credential helper downloads and checksums](https://docs.aws.amazon.com/rolesanywhere/latest/userguide/credential-helper.html)
- [github aws/rolesanywhere-credential-helper](https://github.com/aws/rolesanywhere-credential-helper)
- [Microsoft: install Azure CLI on Linux (dnf)](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli-linux?pivots=dnf)
- [Red Hat RHEL 10: installing the Azure CLI](https://docs.redhat.com/zh-cn/documentation/red_hat_enterprise_linux/10/html/deploying_and_managing_rhel_on_microsoft_azure/installing-the-azure-cli)
- [Google: install the gcloud CLI](https://cloud.google.com/sdk/docs/install)
- [Google: WIF with X.509 certificates](https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-x509-certificates)
- [Microsoft: configurable token lifetimes](https://learn.microsoft.com/entra/identity-platform/configurable-token-lifetimes)
- [Microsoft: revoking service principal tokens with CAE](https://techcommunity.microsoft.com/blog/microsoft-entra-blog/instant-revocation-of-service-principal-bearer-tokens-with-cae/4548192)
- [AWS: ViewOnlyAccess](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/ViewOnlyAccess.html), [SecurityAudit](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/SecurityAudit.html)
- [Azure built-in roles](https://learn.microsoft.com/azure/role-based-access-control/built-in-roles/security), [Key Vault RBAC guide](https://learn.microsoft.com/azure/key-vault/general/rbac-guide)
- [Google: service account credentials](https://docs.cloud.google.com/iam/docs/service-account-creds)
- Community opinion (Reddit): [cert rotation](https://reddit.com/r/aws/comments/1juk4km/iam_roles_anywhere_certificate_rotation/), [launch thread](https://reddit.com/r/aws/comments/vsxvu7/aws_identity_and_access_management_introduces_iam/), [Azure SP vs MI](https://reddit.com/r/AZURE/comments/1mxpsdx/federated_workload_identity_service_principal_vs/), [GCP WIF outside GCP](https://reddit.com/r/googlecloud/comments/1ovzeiw/how_can_i_set_up_workload_identity_federation_for/)
