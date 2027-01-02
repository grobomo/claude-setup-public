<!-- Index: RCA 0196: protected-path PRs held; the OK owner exists, the reviewer blocks on waits and false positives || #4798 -->
# RCA 0196: protected-path worker PRs held (#4798)

## Symptom

The card (#4798, 2027-01-01) counted 12 open protected-path PRs held
and 11367 merge-sweep lines "Protected path: needs the manager's OK"
(decision 0068). PR 4225 (#4732) spent all 5 fix runs at head 948a829
with grade 10/10 and green CI, then raised a fix-cap ask.

## What the PRs actually show (checked 2027-01-01 with gh)

- The OK does have an owner: since #4369 / decision 0302,
  tools/review-worker-pr calls tools/approve-pr for a guarded PR on a
  no-blocking-findings verdict, and that posts the "Manager: OK"
  review has_ok_review() reads. PR 4071 got it at cfe5bc5 and is
  merged; PR 4252 is merged too.
- The held PRs have an automatic "changes" verdict a worker cannot
  fix:
  - PR 4248: "CI not finished at the PR head: run-local-tests". A
    review that ran while CI was still running became a send-back.
  - PRs 4225, 4093, 4153: "has a secret or home-path shape". For 4225
    the SECRET pattern `(token|password|secret)\s*[=:]` matches the
    text "write-deadman-github-token: $*" and "$token =~" in
    modules/deadman/write-deadman-github-token: a false positive.
  - PR 4073: the OK is on old head bb0df7d; the head moved since.

## 5 whys (PR 4248)

1. Why held? Its saved review at ca5520a says changes.
2. Why changes? ci_results() returned "CI not finished" as a fix
   line, and any fix line is a changes verdict.
3. Why a fix line? #4369 treated every non-green CI state the same:
   failed and still-running.
4. Why not caught? No test ran the reviewer with a pending check;
   the guarded-refusal test only uses SUCCESS.
5. Why no alert named it? The sweep line names decision 0068 (the
   manager's OK), not the review that withheld it, so the cause
   looked like "no owner".

## Fix in #4798

CI still running, no CI result yet, or head moved: review-worker-pr
exits 2 with a .retry reason ("CI wait: ..."). The router already
retries an rc 2 review later (#4598) and posts nothing, so no fix
run starts. A failed check is still a changes verdict.

## System that prevents it

Enforced by: tests/test_review_worker_pr_ci_wait.sh (a pending or missing CI result must exit 2 with no review file; a failed check stays a changes verdict)
Proof signal: auto-review changes verdicts with "CI not finished" per week: 0
Check: bash tests/test_review_worker_pr_ci_wait.sh

## Left open (need their own cards)

- The SECRET false positive on "token:" / "token =~" (PR 4225, and
  check 4093 and 4153). Loosening a secret check is a review-policy
  change for the manager (audit-manager-role KEEP_CHECKS).
- The sweep message should name the review verdict that holds the
  PR, not only decision 0068.
- PR 4073: no new review at the refreshed head.

## Sensor

tools/review-worker-pr `ci_wait()` is the sensor for source `rca.0196`.
The first CI wait at a PR head leaves `pr-N-HEAD12.ciwait`; a wait at
the same head past `CI_WAIT_PAIN_MIN` (default 60) minutes raises
`stuck_pr` (source `rca.0196`), which routes to the merger and the
requeue-review runbook. So a PR stuck on CI that never finishes is
seen, not only prevented. Tested in
tests/test_review_worker_pr_ci_wait.sh. There is no uncovered.d entry
(an earlier version had one; the self-change review refused it as a
widened allow-list). The harness scenario pain-0196-stuck-pr checks
the routing of the pain row.
