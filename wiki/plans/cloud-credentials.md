# Plan: cloud credentials for AWS, Azure and GCP (#1158)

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

Community opinion: none found. Reddit could not be read by the research agent; Stack Exchange answers only repeated the vendor docs. To redo with the reddit skill before phase 1.

Prior art (rule 7, "github" search): aws_signing_helper (AWS, credential helper for Roles Anywhere) and aws-vault (ByteNess fork). Neither is vetted yet (rule 6); phase 1 vets aws_signing_helper.

## Design

Same shape on each cloud:
1. A certificate, private key on the server (mode 600, owner claude), from a small private CA the user's account trusts. No secret strings.
2. One role per cloud, read-only first (AWS ReadOnlyAccess minus data reads such as S3 GetObject; Azure Reader; GCP roles/viewer). A write role only on a later card, after the user asks for "build".
3. Short sessions: 1 h on AWS.
4. Audit on: CloudTrail trail to a bucket the role cannot touch; Azure Activity Log; GCP Data Access logs for the projects used.
5. A budget alert to the user's email.
6. Revoke in one step, written in the howto: delete the trust anchor or credential, plus AWS "revoke active sessions".
7. Fallback when the cert path is not wanted: device code login, approved by the user on the phone, per session.

The user does the account-side steps (create the CA trust, the role, the budget) from a short step list in the approval card; the server side (key, cert, CLI config) is a script.

## Phases

0. Manager: refresh community opinion (reddit skill); vet aws_signing_helper and the cloud CLIs (rule 6; distro or vendor packages, pinned).
1. AWS read-only (#1158): script + howto, approval card with the console steps. Test: `aws sts get-caller-identity` and one read; a write call is denied; the call shows in CloudTrail.
2. Azure read-only (#1160): same test with `az account show`, a denied write, Activity Log.
3. GCP read-only (#1161): same test with `gcloud projects list`, a denied write, audit log.
4. Write roles: only after the user picks "build" on #1158; one card per cloud, scoped to named resources.

## Risks

- Key theft from the server: the key only gives a read-only role for 1 h at a time, and revoke is one step. Later: keep the key in the TPM if the VPS has one (not checked).
- Read role still sees data (S3 objects, secrets): exclude data reads from the read-only policy.
- Cost: budgets alert only; read-only roles cannot start resources.
- Audit gaps: Azure misses reads; GCP needs Data Access logs turned on.

## Done when

Each cloud: Claude can read with a cert-based short session, a write is denied, the call is in the audit log, and the howto's revoke step was tested once.
