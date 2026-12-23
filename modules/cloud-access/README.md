<!-- Index: modules/cloud-access README || what each cloud-access part does, how to test it (#2371) -->
# Cloud access

View-only access to AWS, Azure and GCP for the assistant. Each dir has templates and a render script that fills them from a config file. None of them calls the cloud. Plan: [wiki/plans/cloud-credentials.md](../../wiki/plans/cloud-credentials.md).

## Files

- `aws/`: IAM Roles Anywhere role: `trust-policy.json`, `deny-policy.json`, `revoke-before.json`, the example config `cloud-access.conf.example`, and `render-aws-cloud-access.sh`. Has its own README. Guide: [wiki/howto/aws-read-only-access.md](../../wiki/howto/aws-read-only-access.md).
- `azure/`: `render-azure-cloud-access.sh` and the example config `azure-cloud-access.conf.example`. Guide: [wiki/howto/azure-read-only-access.md](../../wiki/howto/azure-read-only-access.md).
- `gcp/`: `render-gcp-cloud-access.sh` and the example config `gcp-cloud-access.conf.example`. Guide: [wiki/howto/gcp-read-only-access.md](../../wiki/howto/gcp-read-only-access.md).

## First time

1. Pick the cloud and read its guide above.
2. Copy the `.conf.example` in its dir, fill in your values.
3. Run the render script with that config and review what it prints.

## Tests

From the `tests/` dir:

```
bash test_cloud_access_aws.sh
bash test_cloud_access_azure.sh
bash test_cloud_access_gcp.sh
```
