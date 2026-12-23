<!-- Index: modules/cloud-access README || what each cloud-access part does, how to test it (#2371) -->
# Cloud access

View-only access to AWS, Azure and GCP for the assistant. Each dir has templates and a render script that fills them from a config file. None of them calls the cloud. Plan: [wiki/plans/cloud-credentials.md](../../wiki/plans/cloud-credentials.md).

## Files

- `aws/`: IAM Roles Anywhere role: `trust-policy.json`, `deny-policy.json`, `revoke-before.json`, the example config `cloud-access.conf.example`, and `render-aws-cloud-access.sh`. Has its own README. Guide: [wiki/howto/aws-read-only-access.md](../../wiki/howto/aws-read-only-access.md).
- `azure/`: `render-azure-cloud-access.sh` and the example config `azure-cloud-access.conf.example`. Guide: [wiki/howto/azure-read-only-access.md](../../wiki/howto/azure-read-only-access.md).
- `gcp/`: `render-gcp-cloud-access.sh` and the example config `gcp-cloud-access.conf.example`. Guide: [wiki/howto/gcp-read-only-access.md](../../wiki/howto/gcp-read-only-access.md).

## First steps

Pick the cloud, read its guide above, then (Azure shown):

```
cd modules/cloud-access/azure
C=azure-cloud-access.conf
cp $C.example ~/$C
# edit ~/$C: fill in your values
bash render-azure-cloud-access.sh ~/$C
```

It prints the steps and runs none. Review them, then run them yourself.

## Tests

From the `tests/` dir:

```
bash test_cloud_access_aws.sh
bash test_cloud_access_azure.sh
bash test_cloud_access_gcp.sh
```
