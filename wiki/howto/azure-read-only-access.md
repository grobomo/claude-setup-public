# Azure read-only access for Claude (#1361)
<!-- Index: Azure read-only access: SP + Reader (#1361) -->

Owner steps. Plan: [cloud-credentials](../plans/cloud-credentials.md), phase 2. Nothing here was run by a worker. The host side (helper user, cert install, expiry alarm) is #1359.

## Design
- A service principal (SP) with a certificate credential, not a managed identity: Conditional Access applies to SPs (community opinion, r/AZURE).
- Role: built-in Reader at subscription scope. It allows `*/read` and excludes secrets (listKeys is an action, not a read). No Key Vault data role.
- Tokens are valid up to 90 min and cannot be revoked, unless the client asks for CAE (capability cp1).

## Setup
1. Put the public cert on a path you can read. Never the key.
2. Copy `modules/cloud-access/azure/azure-cloud-access.conf.example` to an untracked `azure-cloud-access.conf`. Fill in tenant, subscription, SP name, cert path.
3. Print the steps. It never runs them:

```
F=azure-cloud-access.conf
D=modules/cloud-access/azure
R=render-azure-cloud-access.sh
bash $D/$R $F
```
4. Run the printed `az` commands yourself as an owner.

azure-cli comes from packages.microsoft.com, key microsoft-2025.asc, fingerprint AA86F75E427A19DD33346403EE4D7792F748182B (key ID EE4D7792F748182B, "Microsoft Corporation - General GPG Signer", read with gpg --show-keys on 2026-12-19; verify again before install) (not Red Hat's older key). Record only: nothing is installed by this card.

## Test (plan phase 2)
1. Sign in with the cert, then check:

```
az login --service-principal \
  -u APP_ID \
  -t TENANT_ID \
  -p /path/to/cert.pem
az account show
```

   It shows the subscription.
2. A write is denied: `az group create` returns AuthorizationFailed.
3. A secret read is denied: `az keyvault secret list` fails.
4. The Activity Log shows the denied write. Reads are not logged there.

## Revoke
1. Remove the SP cert credential:

```
az ad sp credential delete \
  --id APP_ID \
  --key-id KEY_ID
```

2. Remove the role assignment:

```
az role assignment delete \
  --assignee APP_ID \
  --role Reader \
  --scope /subscriptions/SUB_ID
```

3. Wait 90 min: tokens already issued stay valid up to 90 min.
4. Read the Activity Log for the exposed window.
