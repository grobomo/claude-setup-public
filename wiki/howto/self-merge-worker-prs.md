# Self-merge a worker PR (#286)

A worker merges its own PR, without the manager, when every gate passes. Plan [workers-do-all-work.md](../plans/workers-do-all-work.md) step 3, decision [0052](../decisions/0052-workers-have-full-control.md). The manager grades every merged PR afterwards with `tools/grade-worker-pr N` and writes a [worker-notes](../worker-notes.md) entry per problem.

## Run it

From an up-to-date main checkout, as the worker that owns the PR:

```
git switch main
git pull --ff-only
tools/self-merge-pr --dry-run 12
tools/self-merge-pr 12
```

`--dry-run` checks the gates and stops. It needs `PUBLIC_REPO=owner/repo` in `~/.config/claude-setup/board.env` (or `REPO=` in the environment), like `tools/review-worker-pr`.

## The gates

Cheapest first. The first "no" stops it; anything it cannot read counts as "no" (fail closed).

1. PR: open, not a draft, branch `claudeN/CARD-name` of the account running the tool. A worker merges only its own PR.
2. CI: `gh pr checks` lists at least one check, and every check passed or was skipped. Pending, failed or cancelled -> no.
3. Protected paths: every file of the PR (both names of a rename) goes through `tools/check-protected-paths`, which reads `.github/CODEOWNERS` (howto protect-guard-paths.md, added by #285). A hit -> no; start the PR body with "Protected path: needs the user's review". No checker in the tree -> no.
4. Self-review: `tools/review-worker-pr N` must say `no-blocking-findings` for the PR's head commit. `changes` or `needs-main-review` -> no.

Then `gh pr merge --squash --match-head-commit SHA`, with the head read before gate 1. A push after the gates makes GitHub refuse the merge, so a commit nobody checked never lands.

## The manager sweep (#324)

A worker runs the tool once, at the end of its run, when CI is usually still pending, and the self-review cannot read the private comms repo from a worker account. So `tools/merge-green-worker-prs` runs every `claude-wake.timer` tick as the manager account (after the router, same `ROUTE_ENABLED` flag). For each open PR on a `claudeN/CARD-name` branch it runs `tools/self-merge-pr --owner claudeN PR`: the same four gates, with the expected branch owner given instead of the running uid (a branch without the `claudeN/` prefix is still refused). After a merge it runs `board verify CARD`.

- Conflict (mergeable CONFLICTING): not merged; the router's fix run hands it back to the worker for a rebase.
- CI pending or red: one log line in claude-work.log, no comment (red CI is the worker's fix run).
- Protected path or blocking review: one fixed-text PR comment per head commit, and no new model call for the same commit. A push starts a new try.
- Could not decide (rc 2): retried after `RETRY_GAP` seconds (600).
- STOP-ALL in the state dir: the sweep does nothing.

State: `merge-sweep.json` in the state dir. Test: `bash tests/test_merge_green_worker_prs.sh`.

## Exit codes

- 0: merged (or the dry run passed).
- 1: a gate said no. The output says which and why.
- 2: could not decide (gh, the checker or the review failed, or the head moved). Retry later.
- 4: usage (`--owner` takes a name like claude3).

## Limits

- Not a hard security boundary: workers push with the same GitHub login as the user, so a worker could run `gh pr merge` by hand. The tool is the procedure; the manager's post-merge grade catches a bypass. The GitHub branch rule (protect-guard-paths.md, layer 2) is the hard layer once workers have their own logins.
- The tool judges the PR's file list, so a PR that edits the tool, the checker or CODEOWNERS is caught only once those paths are in CODEOWNERS (`/tools/self-merge-pr` is a follow-up to #285).

## Check it works

`bash tests/test_self_merge_pr.sh` ends with `fail=0`. It uses the real checker when the tree has it, else a fake.
