# 0066 One gated job for the deploy batch (#453)
<!-- Index: 0066 One gated job for the deploy batch (#453) -->

Status: accepted 2026-12-14 (manager, on merge of PR 299); was proposed 2026-12-14 (claude2, card #453; manager accepts on merge)

## Context
Plan #450 phase 4 built `apply-pending-approvals.yml` as a matrix: one `fleet` job per request, run one after another (`max-parallel: 1`, and `sign` needs `deploy`), each calling `deploy-fleet.yml` or `sign-log-cert.yml` by `workflow_call`. The plan assumed "one tap approves every job". GitHub's docs do not say so, so the plan asked for a spike.

Spike results (`spike-fleet-approval.yml`, 2 no-op `fleet` jobs):
- Spike 1, both jobs waiting at once: one tap covered both.
- Spike 2, run 49457868598, job-b needs job-a: the tap at 04:08 approved job-a only. job-b reached the gate after it, its deployment went to `waiting` again (04:08:06) and stayed there until the run was cancelled (04:16:40). Evidence: `gh api repos/OWNER/REPO/deployments/ID/statuses`, approvals API shows 1 approval.

So the sequential matrix costs one tap per request: the batch would save nothing.

## Options
A. Keep the matrix, drop `max-parallel: 1` so all jobs wait at once. But deploy-fleet.yml's concurrency group `deploy-fleet` allows one running and one pending; a third job would cancel the pending one (docs: control-workflow-concurrency, "any existing pending job or workflow in the same concurrency group will be canceled"). Parallel deploys to the same hosts are also unsafe.
B. One `fleet` job that loops over the requests (the plan's fallback).
C. A gate-only job, then ungated jobs. Not possible: the secrets live in the `fleet` environment, so every job that needs them is gated.

## Choice
B. `apply` is the only gated job. It runs `modules/vps-builder/apply-approval-requests.py`, which validates the queue again and runs the same scripts the single workflows run (`run-fleet-deploy.sh`, `sign-log-cert.sh`), so no logic is copied. One failing request does not stop the others; the job fails if any did. The job joins the `deploy-fleet` concurrency group (groups are repo-wide), so a batch and a direct deploy never overlap.

## Consequences
- One tap per batch (spike 1 + 2: a single gated job asks once).
- The `workflow_call` triggers added to deploy-fleet.yml and sign-log-cert.yml (PR 253) are no longer used and are removed.
- The spike workflow is deleted.
- Signing now holds the `deploy-fleet` group for its few seconds; a direct sign-log-cert run is not serialised with the batch (signing touches no host).

Sources: https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments ; https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency
