# AWS read-only access for Claude (owner steps)
<!-- Index: AWS read-only access via Roles Anywhere: owner steps (#1360) -->

Gives Claude a view-only AWS role through IAM Roles Anywhere: a cert from our offline CA buys a 1 h session, no long-lived keys. Plan: [plans/cloud-credentials.md](../plans/cloud-credentials.md) (#1158 phase 1). Decision: ADR 0118 (#1099). Files: `modules/cloud-access/aws/`. The host side (helper user, leaf cert install, expiry alarm) is #1359.

## What the role can do

- AWS managed `ViewOnlyAccess` (list and describe).
- Minus an explicit Deny (`deny-policy.json`) on secret and data reads: `secretsmanager:GetSecretValue`, `ssm:GetParameter*`, `kms:Decrypt`, `lambda:GetFunction` and `GetFunctionConfiguration` (code and env vars), `s3:GetObject`, DynamoDB item reads, `ec2:GetPasswordData`. A Deny always wins over an Allow ([policy evaluation logic](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_evaluation-logic.html)). Some of these may not be in ViewOnlyAccess at all (from memory, not checked); denying them anyway costs nothing and guards against AWS widening the managed policy.
- Sessions last 1 h: `--duration-seconds 3600` on the profile and `--max-session-duration 3600` on the role.
- The trust policy only accepts `rolesanywhere.amazonaws.com`, our trust anchor (`aws:SourceArn`) and our cert's subject CN (`aws:PrincipalTag/x509Subject/CN`), per the [Roles Anywhere trust model](https://docs.aws.amazon.com/rolesanywhere/latest/userguide/trust-model.html).

## Steps

1. Copy `modules/cloud-access/aws/cloud-access.conf.example` to an untracked file outside the repo. Set REGION, CERT_CN (the leaf's CN) and ROLE_NAME.
2. Create the trust anchor from the CA cert (step 1 of the script output, or console: IAM Roles Anywhere, Create trust anchor, paste the CA PEM). Put its ARN and your account id in the config.
3. Run `render-aws-cloud-access.sh CONFIG CA_CERT LEAF_CERT OUTDIR`. It checks the config, writes the filled policies to OUTDIR and prints the `aws` commands. It runs nothing.
4. Run the printed commands (CloudShell works): role, ViewOnlyAccess, the deny policy, the 1 h profile.
5. On the server, the signing helper (`aws_signing_helper`) runs as the helper user (#1359). Pin: download only from the AWS page [credential-helper.html](https://docs.aws.amazon.com/rolesanywhere/latest/userguide/credential-helper.html) and compare its SHA256 with the table on that page; record the version and hash in `wiki/inventory/dependencies.md` before use (rule 6). Not downloaded yet (phase 1b).

## Test list (phase 1b, manager with the owner)

- `aws sts get-caller-identity` shows the role; one read (e.g. `aws ec2 describe-regions`) works.
- A write (e.g. `aws s3 mb`) is denied; `aws secretsmanager get-secret-value` is denied.
- The calls show in CloudTrail.
- An expired, revoked or wrong-CA cert is refused.
- The leaf key is never printed or readable by Claude.
- The revoke steps below are tried once on a throwaway role first.

## Revoke

1. Stop new sessions: disable the profile (or trust anchor), or import a CRL for the leaf.
2. Kill live sessions: run the script again with a 5th argument, the current UTC time (`2026-12-18T12:00:00Z` form), and run the printed `put-role-policy ... revoke-older-sessions` command. It denies every token issued before that time (`aws:TokenIssueTime`), the same policy as the console's "Revoke active sessions" ([docs](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_use_revoke-sessions.html)).
3. Rotate the leaf cert, then read CloudTrail for the exposed window.
