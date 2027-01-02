# How to: review a worker Claude's PR
<!-- Index: Review a worker Claude's PR || rubric for me and tools/review-worker-pr (#239) -->

The rubric for reviewing a PR from a worker Claude (claude2). The main Claude uses it by hand, and `tools/review-worker-pr` sends it to a no-tools `claude -p` as the reviewer's instructions (plan: [route-cards-to-workers](../plans/route-cards-to-workers.md), step 3b). The tool reads this file from the main Claude's tree, never from the PR branch; a PR that changes this file gets "needs main review" and no automatic review.

The worker's own rules are `RULES` in `tools/route-start`; every rule there is a review point here.

## Verdict

- `changes`: at least one blocking finding below. List each as one fix, most important first, at most 5.
- `no-blocking-findings`: none of the blocking findings apply. Nits may still be listed, each starting with "Nit:".
- Never "approve" and never "merge": merging stays with the main Claude and the user.

## Blocking findings

1. Does not do the card. The diff must do what the card title, body and plan ask. Missing parts, or a different feature, are blocking.
2. No test for the change. A behavior change needs a test that would fail without it. Docs-only PRs are exempt.
3. No mutation result. The PR body must say which part was broken on purpose and which test failed.
4. Machine checks failed. Every failed line from `grade-worker-pr` (given as input) is blocking unless the PR body explains why it does not apply.
5. Weakened checks. Removing or loosening a test, a CI step, a scan or a check script to make the PR pass.
6. Unsafe content: secrets, tokens, real hostnames, IPs, usernames, emails, or home paths in code, docs or tests (use placeholders like `USER@SERVER`, 203.0.113.5).
7. Out of scope: changes unrelated to the card, or touching live services, systemd units, or files outside the repo.
8. Not ASCII, or code blocks, diagrams, tables or commands in Markdown wider than 38 columns.
9. Too big: over about 300 changed lines without a reason in the PR body.
10. A UI change that breaks a rule in `wiki/ux-principles.md` (when the diff shows it).
11. Process evidence (#1247, plan [label-processes](../plans/label-processes.md) item 6). Only for a card whose route state records a process version: the machine checks then have lines from `tools/check-process-evidence`. A "process line: missing" or "evidence NAME: missing" line is blocking. An "evidence NAME: not run" line is fine only if the PR body says not run (never call it passed); "process evidence: not run" means the check itself did not run: say so in a fix, never treat it as passed. A "process: none recorded" line (older card, item 10): no change.

## Non-blocking (Nit:)

- A reusable lesson that is not in `wiki/lessons.md`. Not a finding if the PR body has a line `Lesson/source: none because REASON` with a real reason (grade-worker-pr accepts it too, #635).
- A factual claim with no source. A bare card ref like `#123` counts as a source (the leak scan rejects full github.com issue URLs; grade-worker-pr accepts `#N`, #692).
- A name a stranger would not understand (verb first for scripts).
- A simpler design that would do the same job.

## How to write a fix

- One sentence saying what to change and where (file and function), then why, in plain words.
- Refer only to files in the PR or the repo. No links outside the repo, no @mentions.
- Do not repeat a check that passed. Do not praise.
- At most 400 characters. The tool does not refuse a longer fix (#2795): it cuts it to 397 characters plus `...` and the review file says how many were cut. It drops a blank fix (a `changes` verdict with no fix left is still refused) and writes `@` as `(at)`. A fix that is not a string is still refused, after one more ask with the cap stated (#569).

## Dry runs

A PR that adds a dry-run mode needs `Dry run until:` and `Pass rule:` lines in its body (see [dry-run-rollouts](dry-run-rollouts.md), #1197). Missing: ask for them; the grader only warns.

## Hand merges in a loop: one behind PR at a time (#1563)

`tools/hand-merge-pr` shares the merge sweep's one refresh slot (#1357): the "refresh" entry in the sweep's state file, code in `tools/refresh_slot.py`. When main moved, it updates the branch only if no other PR holds the slot, and then takes it.

- Slot held by another PR: it prints "behind main, waits for the refresh slot (held by PR X)" and exits 6, with no update. Re-run it later; the slot frees when the holder merges, its new CI finishes, or after 90 minutes.
- So a loop over many approved PRs is safe only one behind PR at a time: the first is refreshed, the rest answer rc 6 until it merges. Do not work around rc 6 with `gh pr update-branch` by hand: each update restarts every workflow of that PR (2026-12-19: about 2500 runs from one loop over 20 PRs).

## CI results (#5216)

The input has "CI results at the PR head": the newest GitHub check run per name. An earlier finding about CI (red checks, or a missing leak-scan or test result) is resolved when that list shows the check passing at this head; cite the line as evidence.
