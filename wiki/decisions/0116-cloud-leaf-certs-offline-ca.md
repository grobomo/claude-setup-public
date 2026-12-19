# 0116: cloud credentials keep an offline CA and 90-day leaf certs, not short-lived certs (#1261)
<!-- Index: 0116 Cloud certs: offline CA, 90-day leafs (#1261) -->

Topics: security

Status: accepted (manager decision; plan only, no software installed, no boundary change)

## Context
The cloud credentials plan (wiki/plans/cloud-credentials.md, ADR 0106) has an offline private CA that signs one leaf cert per cloud, valid 90 days at most. Phase 0 research found community advice against this: a static 90-day cert is "barely better than a key"; use short-lived certs (about 30 min or less) with automated re-issue.

## Options
- (a) Offline CA, 90-day leaf certs (as planned), leaf key held by a separate helper user that Claude cannot read.
- (b) An online CA on the server issuing short-lived leaf certs (for example a small step-ca or Vault PKI).
- (c) Offline root plus an online intermediate CA on the server, short-lived leafs.

## Choice
(a), and look again at (c) after phase 3.

## Why
- The advice targets certs copied onto hosts where any process can read them. Here the leaf key is unreadable by Claude (helper user behind a local socket), so a prompt injection gets only temporary credentials (1 h), not the cert.
- (b) and (c) put a signing key on the same server. Whoever reads it mints certs for every role that trusts it: a bigger blast radius than one leaf key. (c) limits it to the intermediate, but adds new software to vet (rule 6) and run.
- Re-issue every 90 days is one step for the user; the plan already alarms 14 days before expiry, and an expired cert fails closed.
- The same revoke runbook applies to both.

## Sources
- Community opinion (Reddit, not official docs): https://reddit.com/r/aws/comments/1juk4km/iam_roles_anywhere_certificate_rotation/ and https://reddit.com/r/aws/comments/vsxvu7/aws_identity_and_access_management_introduces_iam/
- https://docs.aws.amazon.com/rolesanywhere/latest/userguide/credential-helper.html
