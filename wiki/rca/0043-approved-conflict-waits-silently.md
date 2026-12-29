# 0043: an approved PR with a conflict and no rebases left waits silently
<!-- Index: RCA 0043: an approved PR with a conflict waits silently || "approved = it merges" in 3 places; 3512.steps is a hot file -->

Found: 2026-12-29 06:20 CST, by the manager, card #4078, while looking for why delegate dl-b5f75421 had no card (secretary item 8645). Stopgap: the manager merged main into PR 3555 by hand at 06:30 CST (one conflict, wiki/queue/3512.steps, re-pinned) and pushed 7f56792db.

## Symptom
PR 3555 (#3946, claude6) was approved, then conflicted with main for 6.5 h (2026-12-29 00:10-06:37 CST). From 02:50 on, nobody was working on it:
- The router logged `#3946 claude6: past the fix cap but approved; no alert (#1584)` 49 times. It sent no secretary item, so the manager was not told.
- The merge sweep logged `has a conflict, not merged; its worker rebases it (router fix run)` 107 times. That was false: the rebase budget was used up (rebases n=3 of 3, fixes noted=0, cap_head empty).
- The split skipped delegate dl-b5f75421 (console live view) for file overlap with PR 3555, so that work had no card either.

## Timeline (CST, 2026-12-29)
- 00:10: first conflict in the sweep log. Fix runs 1 and 2 had already run.
- 00:10-02:50: rebase runs 1-3 of 3. Main merged 8 PRs that edit wiki/queue/3512.steps in 00:00-05:40, so each rebase was stale within about an hour.
- 02:50: rebase run 3 starts. Then the first "past the fix cap but approved; no alert".
- 06:20: the manager finds it. 06:30: hand merge of main, pushed, MERGEABLE.

## Cause chain
1. Why did no one rebase it? The router's fix step (tools/route-cards-to-workers, `fix()`) starts a rebase run only while `rebases.n < rb_max` (3). Past that, `rebase` is False.
2. Why was the manager not told? The next branch (#1584, from 2026-12-19) says: a PR past the fix cap with a manager OK on its head "merges", so send no cap alert and wait. It skips the alert for red CI (#2656) and for a newer send-back (#3980), but not for a conflict. A conflict does not move the head, so the OK still matched.
3. Why was the sweep log wrong? The sweep's `capped()` (tools/route-merge-green-prs) reads only `fixes.noted=1`, which the cap alert sets. The #1584 branch never sets it, so the sweep took the "worker rebases it" branch.
4. Why did no alarm fire? tools/worker-alarm treats an approved PR as a queue state, not a fault (#1425). Its MERGE STALLED alarm needs the queue head to be green and no PR merged for 90 min. Other PRs kept merging, and a conflicting PR is not green.
5. Why did the budget run out so fast? wiki/queue/3512.steps pins every console-runner file by sha256. 22 PRs changed it on main in 30 h. Each merge changes lines near the others, so every open console-runner PR conflicts again. The conflict is mechanical (take main's file, re-pin the PR's files), but a rebase run spends an LLM run on it.

## Why the system let it happen
Three places assume "approved means it will merge on its own": the router's #1584 branch, the sweep's log line and the worker alarm. Each lists reasons a PR cannot merge (red CI, send-back) instead of checking that it can merge now (mergeable, green). The list grew one bug at a time (#2656, #3980), and conflict was never added. No test covers approved + conflict + rebases used up.

## Options (research, rule 7)
- R1. The #1584 branch also skips the "no alert" path on a conflict (`p.get("fix") != "conflict"`), so the cap item goes out with the conflict files. Never silent, but it is one more manager wait.
- R2. A positive check instead of the deny-list: "no alert" only when the PR can merge now (not CONFLICTING or DIRTY, CI not red, no newer send-back). Covers the next unknown reason too.
- R3. Honest signals: the sweep's `capped()` also knows the "approved, conflict, rebases used" state and logs "waits on the manager"; worker-alarm reports an approved PR that conflicts for over N min as a fault (STUCK APPROVED), keyed per PR.
- R4. A machine re-pin for the hot file: when the only conflict is wiki/queue/N.steps pin lines, take main's file and re-pin each gsu-file line to the sha256 of the merged tree (code, not an LLM run). tests/test_queue_3512_steps.sh already proves pin == file. This is how lockfile merge drivers work.
- R5. Keep the manager OK across such a re-pin when the PR diff vs main is unchanged except verified pin hashes. Changes the tier S OK rule (decision 0114), so it needs the user's yes; it belongs with card #4037 (plan 3957 card 9), not here.
- R6. More rebases (raise MAX_REBASES, or reset the count on a new OK). Rejected alone: with 22 pin edits in 30 h any fixed budget runs out; it only moves the wait.

Community and prior art (not official docs):
- Renovate recreates its own conflicted PRs from the base branch head on its own, with no rebase cap, and stops only when a human pushes to the branch ("rebaseWhen: conflicted"). So the owner of a PR keeps it mergeable; there is no point where it silently stops.
- Lockfile tools (npm-merge-driver, lockfile-conflicts, composer-git-merge-driver) resolve conflicts in generated files by regenerating them, not by text merge. Composer's docs: let the tool regenerate the hash. That is R4.
- Reddit r/git: searched "merge conflict lockfile custom merge driver regenerate" through the quarantined reader; no thread on topic (the summary names only unrelated threads). Stack Overflow and Server Fault: not checked (the fetch tools cannot reach them).

Existing projects (web search "github bot auto rebase conflicted pull requests"): Renovate, Mergify (rebase action), GitHub merge queue. None runs on our board and router, and the repo's router already owns its PRs, so build on it. A git merge driver (R4 as `.gitattributes`) needs each clone's .git/config; the router can run the re-pin itself instead.

In this repo: [decision 0145](../decisions/0145-p0-standby-adopts-unrouted-conflicts.md) rebases an approved, conflicting PR only when it has no route row (orphan); PR 3555 had one, so it took the capped path. [Lesson 1428](../lessons/1428-index-from-pages.md) says a committed generated file keeps conflicting; the steps pins cannot be generated at gsu time (the pin is what the user approves), so R4 re-pins at merge time instead.

## Choice
1. R2 + R3, one card: no silent path (positive merge check, honest sweep log, STUCK APPROVED alarm), with the test that was missing.
2. R4, one card: machine re-pin before a rebase run is spent on a pin-only conflict.
3. R5 goes to #4037 as a note (user yes needed). R6 rejected.

## Fix
None in this page. Each fix is a card, and its PR names this RCA.

## Prevention
- The missing test: approved PR + conflict + rebases used up must send exactly one cap item and the sweep must not say "its worker rebases it".
- Rule for "it will happen on its own" shortcuts: check that it can happen now; never list the reasons it cannot ([lesson 4078](../lessons/4078-will-merge-needs-can-merge-now.md)).

Evidence (manager-only): kept-output 20261229-064631-Fl8c6M.txt and 20261229-064642-LPkdcs.txt.

Sources:
- https://docs.renovatebot.com/updating-rebasing/
- https://www.npmjs.com/package/npm-merge-driver
- https://www.npmjs.com/package/lockfile-conflicts
- https://getcomposer.org/doc/articles/resolving-merge-conflicts.md
- https://reddit.com/r/git/comments/1ytq9a0/the_3_git_undo_buttons_and_when_to_use_each/ (search hit, off topic)
