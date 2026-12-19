# cloud-access/aws

Templates and a render script for a view-only AWS role reached through IAM Roles Anywhere (#1360). Never calls AWS.

First time: read [wiki/howto/aws-read-only-access.md](../../../wiki/howto/aws-read-only-access.md). Then:

```
render-aws-cloud-access.sh \
  CONFIG CA LEAF OUTDIR
```

Test: `bash tests/test_cloud_access_aws.sh`.
