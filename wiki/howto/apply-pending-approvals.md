# Apply queued fleet requests with one run (#453)
<!-- Index: Apply queued fleet requests with one run || (#453) -->

Part of the approval queue (plan #450, PR 245, phase 4).

## Steps
1. A manager-reviewed PR puts the requests in `wiki/queue/deploy-requests.json` (a JSON list, at most 5). Kinds: `deploy-fleet` (`tags`, optional `limit`, `apply`) and `sign-log-cert` (`name`, `csr_b64`). The file is `[]` when nothing is queued.
2. Start the `apply-pending-approvals` workflow on main (Actions tab, or `gh workflow run apply-pending-approvals.yml`). `allow_apply` is off by default: every request runs as a dry run, even one with `apply: true`.
3. A `validate` job checks every request first. It has no environment, so a bad request fails with no approval asked.
4. One `apply` job on the `fleet` environment then runs every request in turn. Approve once in the run page: one tap covers the whole queue (spike below). Each request prints `== N/M ...` and `-> ok` or `-> FAILED`; the last line is `results: ok=N failed=M`. One failing request does not stop the others. Signed certs are in the `host-certs` artifact.
5. Empty the file in a follow-up PR.

## Spike: does one tap cover all jobs?
Throwaway workflow `spike-fleet-approval.yml` (2 no-op jobs on `fleet`). GitHub's docs do not say. Spike 1 (2026-12-14, 2 jobs waiting at the same time): one tap covered both (approvals API: 1 record for fleet,fleet; both started 02:04:16 UTC).

Spike 2 (2026-12-15, job-b needs job-a, like the first batch's `max-parallel: 1` matrix): job-b asked again. The tap approved job-a only; job-b's deployment went back to `waiting` until the run was cancelled (run 49457868598, deployment statuses). So the batch is now ONE gated job that loops (decision 0066), and the spike workflow is deleted.

Docs: https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments

## Status of the workflow files
The one-job version is on main since #909 (the manager applied the patch from PR 299; worker tokens cannot push `.github/workflows`). It uses the same container image as deploy-fleet.yml. Before that, main still had the matrix version, so run 49933240175 (#831) asked for one tap per deploy job.
