# Worker notes: corrections from review
<!-- Index: Worker notes: corrections from review (#275) || workers read it first -->

Read this first, every card (#275). Each entry is one correction the manager made in a review: what was wrong and the rule of thumb. The manager adds an entry when requesting changes on, or fixing, a worker PR. Newest last. Reusable lessons for everyone go in lessons.md; this page is the short list of "do not do that again".

Format: `## YYYY-MM-DD #card: short title`, then two bullets: "- Wrong:" (what was wrong) and "- Rule:" (the rule of thumb).

## 2026-12-13 fix runs: rebase dropped a commit subject
- Wrong: a commit subject starting with "#" vanished in a rebase (git treats "#" lines as comments).
- Rule: rebase with `git -c core.commentChar=';'`.

## 2026-12-13 fix runs: append-only files on conflict
- Wrong: a conflict in wiki/lessons.md kept one side only.
- Rule: in append-only files keep both sides and the blank line between entries.
## 2026-12-14 mutation checks: fixed /tmp backup name
- Wrong: `cp file /tmp/x.bak` for a mutation check; the name belonged to another worker, the cp failed and the restore copied their file over mine (lessons 249, 312, 363, 402, 409, 412, 428).
- Rule: use `tools/run-mutation FILE OLD NEW -- TEST_CMD...` (mutates a temp copy, never the real tree; `--file MUTANTS` for several). Never edit in place and restore by hand: `git checkout -- FILE` deleted a worker's uncommitted feature (#515, #519).

## 2026-12-14 #438, #453: push refused for .github/workflows
- Wrong: a commit that adds or edits a file under `.github/workflows/` cannot be pushed; worker tokens lack the `workflow` scope, so the card ended in a FLAG with no PR.
- Rule: keep workflow files out of the commit; put their full YAML in the PR body for the manager to apply (lesson 337).

## 2026-12-15 #670: comms-app changes need the browser check before push
- Wrong: workers pushed comms-app fixes blind and used up the 2 fix runs on CI round trips.
- Rule: before pushing anything under `modules/comms-app/`, run `tools/check-comms-app-browser` and paste its FAIL lines (or the skip line) in the PR. See wiki/howto/check-comms-app-in-browser.md.

## 2026-12-16 #911: a left-over manager step goes under "## Needs the manager"
- Wrong: a workflow patch sat in a PR body with no owner; nobody applied it for a day (lesson 909).
- Rule: any step only the manager can do (apply a workflow patch, a sudo command) goes under a heading `## Needs the manager` in the PR body. After the merge the sweep opens a manager card with that section. Put the whole step there, not a pointer.

## 2026-12-17 #1252: a big diff needs a split or a reason
- Wrong: PR 987 changed 415 lines with no word on size; the grader's size check failed (`MAX_LINES, MAX_FILES = 400, 15` in tools/grade-worker-pr) and the review asked for a split after the merge (#1132).
- Rule: over the limit, move docs, wiki and lesson changes into a second PR, or add a line `Size: one unit because REASON` to the PR body (e.g. code plus its test). Check with `tools/grade-worker-pr --preflight` before opening.

## 2026-12-21 #1782: a run stops at 60 min
- Wrong: a run that hit the 60 min limit left no output, and untracked new files were never saved (save-worker-wip does `git add -u`).
- Rule: commit and push after each passing test. A new file is saved only once it is committed or `git add`ed. The router now saves a cut-off run's branch, but only what is committed or tracked.

## 2026-12-21 #2005: repeat runs overloaded the shared host
- Wrong: a flake proof ran 20-50 test copies in parallel (PR 1773 reports "load ~26"); the host has 2 CPUs and other workers, and the router held two of them back as host-busy meanwhile.
- Rule: repeat runs go one after another under `nice -n 10`, at most 2 at a time; for many tries, shrink the repro (a micro-repro loop) instead of running the full test in parallel.

## 2026-12-21 #2023: read step output as text, not ASCII
- Wrong: `approval-queue` read run.log as strict ASCII, so one UTF-8 byte in step output made `after` die and left passed cards in Pending approval; the watcher then marked the run done anyway, and its note called a "(check was ok)" skip "stopped at a check".
- Rule: only plan.md is strict ASCII; read run.log with `errors="replace"`. A watcher marks work done only on success (retry, cap, then alert), and a note text covers every branch of the log it summarises.

## 2026-12-22 #2062: ask fresh before "ended without a PR"
- Wrong: the run-end check used the tick's route-prs snapshot (prs_env keeps it for the whole tick, #1350), so a PR opened minutes before the run ended was missed and counted as a failure (card 1900, PR 1681).
- Rule: before a verdict that counts a failure on "no PR", ask again with the cache off (`prs(..., fresh=True)`).

## 2026-12-22 #2019: a merged full PR on a Queued card -> Verify
- Wrong: the start path saw a merged PR (card 1900, PR 1681 merged by hand-merge-pr) and unlabelled the card to the manager, so nothing moved it to Verify.
- Rule: a merged full PR means done (a partial title, #1817, means more work): run `route-act verify-merged N PR` (board verify with the PR's How to test). Unlabel only if that fails.

## 2026-12-29 #4199: new tests need the hermetic header
- Wrong: PRs 3736, 3759, 3760, 3762 added tests/*.sh without the hermetic header (#4089) and went red in CI (RCA 0071).
- Rule: the first line after the shebang of every new tests/*.sh is `. "$(dirname "$0")/lib/hermetic-header.sh"` (tests/lib/hermetic-header.sh). Do not copy an allow-listed old test's top. Pre-push now refuses a pushed test without it.

## 2026-12-30 #2663: a PR held for another card becomes a draft
- Wrong: PR 2278 was held (03:22) until a later card shipped; it stayed a normal open PR for 6.5 h, so the scorecard and the OLD PR alarm counted it as a stalled PR (8.2 h, limit 4).
- Rule: when a review says "hold until X", run `gh pr ready --undo N` and say so in the comment. The scorecard and OLD PR alarm skip drafts; the merge sweep already does. Un-draft (`gh pr ready N`) when X is done.

## 2027-01-01 #4869: a "Fix"/"Fix-worked" title needs an RCA line, and extra files need a reason
- Wrong: PR 4317 (#4859) had "Fix-worked" in the title but no `RCA:` line, so the rca check failed; it also touched tests/claim-gate-posters.txt (a new poster must be listed or run-local-tests fails) without saying why, and never showed run-local-tests passing after the send-back.
- Rule: a title with fix/bug needs `RCA: wiki/rca/NNNN-name.md` or `RCA: none WHY` (3+ words) in the body. Name each file the card did not list and why it is needed, and paste the run-local-tests result.
