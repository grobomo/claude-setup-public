# Plan: cloud credentials for AWS, Azure and GCP (#1158)
<!-- Index: Cloud credentials for AWS, Azure, GCP (#1158) || planned -->

Status: planned (2026-12-17), manager decision (ADR 0106). Cards: #1158 (AWS), #1160 (Azure), #1161 (GCP).

## Goal

Claude on the server can use the user's AWS, Azure and GCP accounts with the least risk: no long-lived keys on disk, least privilege, every call logged, easy to revoke, and the user never pastes a secret into chat.

## Facts (checked 2026-12-17, official docs)

- AWS IAM Roles Anywhere: a workload outside AWS gets temporary credentials by signing with an X.509 certificate that a trust anchor (your own CA) vouches for; sessions last 15 min to 12 h. https://docs.aws.amazon.com/rolesanywhere/latest/userguide/introduction.html
- AWS IAM Identity Center (SSO) device code: `aws sso login --use-device-code` prints a code that the user approves in a browser; no key on disk. https://docs.aws.amazon.com/cli/latest/userguide/sso-configure-profile-token.html
- AWS revoke: an inline policy that denies tokens issued before a time ("Revoke active sessions"). https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_use_revoke-sessions.html
- Azure: a service principal can sign in with a certificate instead of a secret (`az login --service-principal --certificate`). Workload identity federation needs an OIDC issuer the server does not have. Device code: `az login --use-device-code`. https://learn.microsoft.com/en-us/cli/azure/authenticate-azure-cli-service-principal
- GCP workload identity federation accepts X.509 certificates (no service account key). Fallback: `gcloud auth login --no-browser`. https://cloud.google.com/iam/docs/workload-identity-federation-with-x509-certificates
- Audit: CloudTrail keeps 90 days of management events by default; the Azure Activity Log records writes, not reads; GCP Data Access logs are off by default (Admin Activity is on).
- Budgets on all three clouds alert; they do not stop spending.

Phase 0 facts (checked 2026-12-17):
- Roles Anywhere session: durationSeconds 900-43200; the final length is the lower of the profile's and the request's; a request over the role's MaxSessionDuration fails. https://docs.aws.amazon.com/rolesanywhere/latest/userguide/authentication-create-session.html
- GCP: the impersonated service account token lasts 1 h by default (`--service-account-token-lifetime-seconds`). X.509 federation needs a recent gcloud (538.0 or later per a summary of the page; check the exact number when installing). https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-x509-certificates
- Entra (Azure) access tokens last a random 60-90 min; a token lifetime policy can shorten them to 10 min at least. https://learn.microsoft.com/en-us/entra/identity-platform/configurable-token-lifetimes

Vetting (rule 6, review only, nothing installed):
- awscli2 2.40.0: AlmaLinux appstream, a distro package. Prefer it.
- aws_signing_helper: aws/rolesanywhere-credential-helper, Apache-2.0, AWS-maintained since 2022, active; v1.8.7 (2026-12-11) fixed dependency vulnerabilities. Binaries only from rolesanywhere.amazonaws.com; Linux x86_64 SHA256 f11193c03ec71aec6f0f7523b734ba8d439f7c85dc09fa77011ea5e67ae33061. The docs list no signature for the Linux binary (only macOS and Windows), so pin the hash or build from the tagged source. Has `serve` mode (127.0.0.1:9911, IMDSv2-style), which fits the helper user design, and PKCS#11/TPM keys. https://docs.aws.amazon.com/rolesanywhere/latest/userguide/credential-helper.html
- google-cloud-cli: vendor repo packages.cloud.google.com (cloud-sdk-el10-x86_64), key rpm-package-key-v10.gpg; needs libxcrypt-compat. https://docs.cloud.google.com/sdk/docs/install
- azure-cli 2.94.1: vendor repo from packages.microsoft.com/config/rhel/10/packages-microsoft-prod.rpm, key microsoft-2025.asc. https://learn.microsoft.com/en-us/cli/azure/install-azure-cli-linux?pivots=dnf

Community opinion (Reddit, not official docs):
- AWS: static 90-day certs are "barely better than keys"; prefer short-lived certs with automated re-issue. Gotcha: trust anchor expiry breaks policy conditions. Roles Anywhere pays off mainly with an existing PKI; Vault as the CA is common. https://reddit.com/r/aws/comments/1juk4km/iam_roles_anywhere_certificate_rotation/ https://reddit.com/r/aws/comments/vsxvu7/aws_identity_and_access_management_introduces_iam/
- Azure: prefer managed identities, then federated credentials; certs over secrets; rotation is hard because consumers switch late. https://reddit.com/r/AZURE/comments/1qvp9cy/automating_app_registration_secret_rotation/ https://reddit.com/r/AZURE/comments/1bh0kb5/trying_to_understand_why_azure_app_access_is_more/
- GCP: no relevant thread on X.509 federation.
- Decision on cert length: ADR 0116 keeps the offline CA and 90-day leafs (the leaf key is unreadable by Claude); an online intermediate CA is looked at again after phase 3.

## Design

Same shape on each cloud:
1. A private CA made offline, never on the server (the CA key can mint certs for every role that trusts it). It signs one leaf cert per cloud, valid 90 days at most; each role trusts only that CA and the leaf's subject name.
2. The leaf key is unreadable by Claude: it belongs to a separate system user that runs the signing helper behind a local socket, so Claude gets only temporary credentials. Mode 600 owned by claude would not stop Claude itself or a prompt injection.
3. One role per cloud, view-only first, with no data or secret reads: an explicit allowlist plus denies for secret, parameter, decrypt and function-config reads. Base roles (AWS ViewOnlyAccess or SecurityAudit, GCP roles/browser or a custom role, Azure Reader) are checked in phase 0 for what they leak. A write role only on a later card, after the user asks for "build".
4. Short sessions: AWS capped at 1 h on the Roles Anywhere profile and the role; Azure tokens last 60-90 min and GCP tokens 1 h; neither can be cut short (checked in phase 0, [0118](../decisions/0118-cloud-cli-sources.md)).
5. Audit: a trail kept longer than 90 days in a place the role cannot touch, log file validation on; one alert on denied calls or a new source IP. Azure Activity Log; GCP Data Access logs (they cost money).
6. A low budget alert to the user, where Claude cannot mute it. Reads also cost (requests, log storage).
7. Revoke runbook: AWS CRL or disable the profile, then "revoke active sessions"; Azure remove the cert from the app; GCP delete the provider. Then rotate and read the logs for the exposed window.
8. Cert expiry: alarm 14 days before; an expired cert fails closed and files a card, never a fallback to a key.
9. Fallback: device code login, shown to the user on the phone (nothing typed into chat). Needs the user each time, so not for unattended work; AWS needs Identity Center for it.

The user does the account-side steps (create the CA trust, the role, the budget) from a short step list in the approval card; the server side (key, cert, CLI config) is a script.

## Phases

0. Done 2026-12-17 (built: #1261; see Phase 0 facts above). Manager: refresh community opinion (reddit skill); vet aws_signing_helper and the cloud CLIs (rule 6; distro or vendor packages, pinned, gcloud new enough for X.509); check the role and token facts above.
0.5. Worker card: shared cert lifecycle: the helper user and socket, cert install with a mode and git check, expiry alarm, revoke runbook. Built once for all three clouds.
1. AWS read-only (#1158): script + howto, approval card with the console steps. Test: `aws sts get-caller-identity` and one read; a write and a secret read are denied; the call shows in CloudTrail; an expired, revoked or wrong-CA cert is refused; the key is never printed. The revoke runbook is tried on a throwaway role first.
2. Azure read-only (#1160): same test with `az account show`, a denied write, Activity Log.
3. GCP read-only (#1161): same test with `gcloud projects list`, a denied write, audit log.
4. Write roles: only after the user picks "build" on #1158; one card per cloud, scoped to named resources.

## Risks

- Key theft: Claude cannot read the leaf key (helper user); a stolen key gives a view-only role, about 1 h per token, until revoked. Azure and GCP tokens already issued stay valid up to about 90 min (Azure) or 1 h (GCP).
- View-only roles still leak: denies for secret reads; phase 0 checks each base role.
- Cost: budgets alert only; reads and logs cost a little; view-only roles cannot start resources.
- Audit gaps: Azure misses reads; GCP needs Data Access logs turned on.

## Done when

Each cloud: Claude can read with a cert-based short session, a write is denied, the call is in the audit log, and the howto's revoke step was tested once.
