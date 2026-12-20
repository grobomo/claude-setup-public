# Revoke and replace the cloud cert (#1388, part 4 of #1359)
<!-- Index: Revoke and replace the cloud cert (#1388) -->

Use when the leaf cert or key may be exposed (a leak, a prompt injection, a lost disk), or on a schedule to rotate. Plan: [cloud-credentials](../plans/cloud-credentials.md) design 7. Tool sources: decision [0118](../decisions/0118-cloud-cli-sources.md). The account-side steps need the user (their console or login); the server steps are the same for all clouds. Each cloud section is checked against its official docs (links inline). The plan's done-rule: try the revoke once on a throwaway role per cloud before relying on it.

Order matters: cut the cloud trust first (stops new sessions), then end live sessions, then fix the server, then replace.

## 0. Note the time
Write down the UTC time you start (`date -u`). The exposed window runs from the last known-good moment to this time; step 5 reads the logs for it.

## 1. AWS (IAM Roles Anywhere)
Token life is the profile/role session length (1 h, decision 0118).
1. Stop new sessions. Either import a CRL that lists the leaf serial (the CA owner, offline, makes the CRL; the CLI command is `aws rolesanywhere import-crl`), or disable the profile (`disable-profile`) or the trust anchor (`disable-trust-anchor`). Disabling is fastest and needs no CA. Imported CRLs are only used for certs from the CA that signed them, and a CRL is never expired by AWS, so re-import after each new CRL. Source: [trust model, Revocation](https://docs.aws.amazon.com/rolesanywhere/latest/userguide/trust-model.html#revocation).
2. End live sessions. In the IAM console: Roles, the role, "Revoke sessions" tab, "Revoke active sessions". IAM adds the inline policy `AWSRevokeOlderSessions`, which denies every session issued before now plus about 30 s. Needs `PutRolePolicy`. Source: [revoke role sessions](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_use_revoke-sessions.html).
3. Clear cached creds on the server: delete `~/.aws/cli/cache` (same page).
4. Check: a call with the old cert is refused (`aws sts get-caller-identity` through the helper fails).
5. Replace: see section 4, then remove `AWSRevokeOlderSessions` only after the new cert works (new sessions issued after the stamp are not affected by it, so it may stay).

## 2. Azure (service principal with a cert)
Access tokens already issued last up to about 90 min and cannot be revoked unless the client asked for CAE (decision 0118). Say so in the incident note.
1. List the app's cert credentials: `az ad app credential list --id APP_ID --cert`. Find the key id that matches the leaf (compare the thumbprint).
2. Delete it: `az ad app credential delete --id APP_ID --cert --key-id KEY_ID`. New logins with that cert stop at once. Source: [az ad app credential](https://learn.microsoft.com/en-us/cli/azure/ad/app/credential?view=azure-cli-latest).
3. If the exposure is serious, also disable the service principal in the Entra portal until the new cert is in (the 90 min tail still applies to old tokens).
4. Replace: add the new public cert with `az ad app credential reset --id APP_ID --cert @NEW.crt --append` (public cert only, never the key). Same source page.
5. Check: `az login --service-principal` with the old cert fails; with the new one works.

## 3. GCP (workload identity federation, X.509)
Impersonated tokens last 1 h by default and cannot be revoked (decision 0118).
1. Delete the provider: `gcloud iam workload-identity-pools providers delete PROVIDER --workload-identity-pool=POOL --location=global` (add `--project`). This stops new token exchanges. Source: [gcloud reference](https://docs.cloud.google.com/sdk/gcloud/reference/iam/workload-identity-pools/providers/delete). That page does not say how long a deleted provider can be restored; do not rely on undelete.
2. Optional, faster for one cert: remove the compromised CA/cert from the provider's trust store instead of deleting it (see [WIF with X.509](https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-x509-certificates)). Not tested here.
3. Replace: create the provider again (`providers create-x509`, decision 0118) with the new trust store, then `create-cred-config`.
4. Check: a token exchange with the old cert fails; the new one works.

## 4. Server side and the new cert
1. Stop the helper (root, user-approved gsu run). Delete `/etc/cloud-cert/leaf.key` and `leaf.crt`.
2. The CA owner (offline) issues a new leaf, 90 days at most, with a new key. Never reuse the old key.
3. Install it with `modules/security/cloud-cert/install-cloud-leaf-cert.sh CERT KEY` (see its README), then delete the source key.
4. Start the helper and run the check line of each cloud above.
5. If the CA key itself may be exposed, this is not enough: replace the CA and every trust anchor, provider and app credential that trusted it.

## 5. After: read the logs
For the exposed window from step 0: AWS CloudTrail (source identity is the cert CN, session name is the cert serial in hex), Azure Activity Log (writes only; reads are not logged), GCP Admin Activity (Data Access only if turned on). Look for calls from new IPs and denied calls. File a card with what was found and what rotated.

## 6. Test on a throwaway
Before relying on this, run sections 1-3 once on a throwaway role/app/pool per cloud and note the date here. Not yet done (needs the user's accounts).
