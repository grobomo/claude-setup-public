# 0106: cloud credentials: certificate, short sessions, read-only first
<!-- Index: 0106 Cloud credentials: certificate, short sessions, read-only first -->

Status: accepted, provisional until phase 0 vetting (manager decision, card #1158; cards #1160, #1161; plan reviewed by a fresh subagent).

## Context
The user wants Claude to use AWS, Azure and GCP and asked for the safest way to grant credentials (#1158). A key on the server can be stolen or leaked into a log; a broad role turns a mistake into damage or cost.

## Options
1. Long-lived access keys / client secrets in a config file.
2. Device code login: the user approves each session on the phone.
3. Certificate-based short sessions: AWS IAM Roles Anywhere, Azure service principal with a certificate, GCP workload identity federation with X.509.
4. Cloud-side federation from an OIDC issuer (not available on a plain VPS).

## Choice
3 as the default, 2 as the fallback. The CA stays offline; the leaf key is held by a separate user that Claude cannot read. One view-only role per cloud first (data reads excluded); write roles only on later cards after the user asks. Audit logs and a budget alert on each cloud. Plan: plans/cloud-credentials.md.

## Why
- No secret string Claude can read; a stolen key gives a read-only role for at most 1 h and is revoked in one step.
- Device code needs the user for every session, which unattended work cannot wait for; kept as the fallback.
- Option 1 is what the vendors advise against; option 4 needs an issuer we do not run.
- Read-only first limits a mistake to a read; budgets only alert, so a role that cannot start resources is the real cost cap.
