# Apply queued fleet requests with one run (#453)

Part of the approval queue (plan #450, PR 245, phase 4).

## Steps
1. A manager-reviewed PR puts the requests in `wiki/queue/deploy-requests.json` (a JSON list, at most 5). Kinds: `deploy-fleet` (`tags`, optional `limit`, `apply`) and `sign-log-cert` (`name`, `csr_b64`). The file is `[]` when nothing is queued.
2. Start the `apply-pending-approvals` workflow on main (Actions tab, or `gh workflow run apply-pending-approvals.yml`). `allow_apply` is off by default: every request runs as a dry run, even one with `apply: true`.
3. A `validate` job checks every request first. It has no environment, so a bad request fails with no approval asked.
4. Each request then runs as a job of the `fleet` environment. Approve in the run page. How many taps this takes is the spike result below.
5. Empty the file in a follow-up PR.

## Spike: does one tap cover all jobs?
Throwaway workflow `spike-fleet-approval.yml` (2 no-op jobs on `fleet`). GitHub's docs do not say. Spike 1 (2026-12-14, 2 jobs waiting at the same time): one tap covered both (approvals API: 1 record for fleet,fleet; both started 02:04:16 UTC).

Spike 2 (pending): the batch runs its jobs one after another (`max-parallel: 1`, and `sign` needs `deploy`), so a later job reaches the gate after the tap. Spike 2 makes job-b wait for job-a. If job-b asks again, the batch costs one tap per request; the fix is then to start all jobs together or one job that loops over the requests. After the result, delete the spike workflow.

Docs: https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments

## Status of the workflow files
On main since PR 253 (the manager applied them; worker tokens cannot push `.github/workflows`).
