# cloud-access/aws

Templates and a render script for a view-only AWS role reached through IAM Roles Anywhere (#1360). Never calls AWS.

First time: read [wiki/howto/aws-read-only-access.md](../../../wiki/howto/aws-read-only-access.md). Then:

```
render-aws-cloud-access.sh \
  CONFIG CA LEAF OUTDIR
```

Test: `bash tests/test_cloud_access_aws.sh`.

## The parts
- `cloud-access.conf.example`: copy it to an untracked file and fill in account id, trust anchor ARN, certificate name, region and role name. The only input you edit.
- `deny-policy.json`: template for the deny policy attached to the role.
- `revoke-before.json`: template that denies sessions issued before a time; the script fills in `__REVOKE_BEFORE__`.
- `trust-policy.json`: template for who may assume the role (the Roles Anywhere trust anchor).
- `render-aws-cloud-access.sh`: fills the templates from your config and prints the steps for the account owner.
