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

## Exit codes

- 0: merged (or the dry run passed).
- 1: a gate said no. The output says which and why.
- 2: could not decide (gh, the checker or the review failed, or the head moved). Retry later.
- 4: usage.

## Limits

- Not a hard security boundary: workers push with the same GitHub login as the user, so a worker could run `gh pr merge` by hand. The tool is the procedure; the manager's post-merge grade catches a bypass. The GitHub branch rule (protect-guard-paths.md, layer 2) is the hard layer once workers have their own logins.
- The tool judges the PR's file list, so a PR that edits the tool, the checker or CODEOWNERS is caught only once those paths are in CODEOWNERS (`/tools/self-merge-pr` is a follow-up to #285).

## Check it works

`bash tests/test_self_merge_pr.sh` ends with `fail=0`. It uses the real checker when the tree has it, else a fake.
