# Apply queued fleet requests with one run (#453)

Part of the approval queue (plan #450, PR 245, phase 4).

## Steps
1. A manager-reviewed PR puts the requests in `wiki/queue/deploy-requests.json` (a JSON list, at most 5). Kinds: `deploy-fleet` (`tags`, optional `limit`, `apply`) and `sign-log-cert` (`name`, `csr_b64`). The file is `[]` when nothing is queued.
2. Start the `apply-pending-approvals` workflow on main (Actions tab, or `gh workflow run apply-pending-approvals.yml`). `allow_apply` is off by default: every request runs as a dry run, even one with `apply: true`.
3. A `validate` job checks every request first. It has no environment, so a bad request fails with no approval asked.
4. Each request then runs as a job of the `fleet` environment. Approve in the run page. How many taps this takes is the spike result below.
5. Empty the file in a follow-up PR.

## Spike: does one tap cover all jobs?
Throwaway workflow `spike-fleet-approval.yml` (2 no-op jobs on `fleet`). GitHub's docs do not say. Result: pending (the manager routes the run, the user counts the prompts). If it takes one tap per job, the fallback is one job that loops over the requests. After the result, delete the spike workflow.

Docs: https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments

## Status of the workflow files
Worker tokens cannot push `.github/workflows` (worker-notes). The YAML (batch, spike, and the `workflow_call` edits to deploy-fleet and sign-log-cert) is in the PR body for the manager to apply.
