# Retire list: Phase 5 pair 2 (review and merge) (#1932)
<!-- Index: Retire list, Phase 5 pair 2 || exact files, units, tests of the old review and merge path, what stays and why (part of #1728) -->
Topics: board-and-github workers testing

Status: proposed, for step 13 of wiki/plans/rebuild-phase-5.md (delete pair 2). Nothing is deleted here. Same format as wiki/plans/retire-list-phase5-pair1.md. Every hit count below is `git grep -l -e NAME origin/main` on 2026-12-21 (files, not lines). Key: delete = after `tools/cutover review new` plus 3 clean days; keep = stays; no = a prior step is needed.

## Findings that change the plan

1. `tools/review-worker-pr` is NOT manager-only. It is the auto-reviewer. `tools/self-merge-pr` runs it (its gate 4 reads the saved review), `tools/route-cards-to-workers` runs it (`ROUTE_REVIEW_CMD`, line 3176), `modules/review-agent/brief-manager-pr` loads it, and the sweep reads its saved files for follow-up cards (#949). The hub verdict is checked IN ADDITION to these gates (`route-merge-green-prs` around line 1149: `vok` is required, then `self-merge-pr --saved-review` still runs). Plan step 13 said "if only the manager path used them": they did not. Verdict: keep.
2. The sweep has no single "comment-reading branch". The old OK is read as a file `pr-N-HEAD12.ok` in the review dir, written by `tools/approve-pr` (from a "Manager: OK" review) and carried by `tools/carry-pr-ok`. That logic is the protected-path (tier S) branch, and the plan keeps the mirrored OK review "until Phase 6". So the sweep part to delete is small (see A).
3. `tools/run-deep-review` and `run-deep-review-agent` are the release-candidate deep review (`wiki/howto/cut-a-release.md` line 65), not the per-PR manager review. Not part of pair 2. Keep.
4. The PR-review wake line is already guarded by the switch (`is-new review`, wake-idle-claude.sh line 347). Deleting means removing the old branch and `review_wait`; the file stays until pair 3.

## A. Merger (route-merge-green-prs): delete only the dead old-switch code

- `tools/route-merge-green-prs` (1644 lines). Check: `git grep -c -e review_word origin/main -- tools` gives 2 hits, both in this file. After cut-over `word` is never `old`: delete the `word != "old"` fallbacks and the `old` return in `review_word()` (about 15 lines). Keep the `shadow` branch until the ledger is no longer read. Test: tests/test_route_merge_green_prs.sh and tests/test_merge_hub_verdicts.sh edit the `old` cases.
- KEEP the `.ok` code (`ok_is_comment`, `has_ok_review`, `carry_ok`, `approved_protected`, `alert_ok_comment`; check: `git grep -c -e alert_ok_comment origin/main -- tools` = 1 file, 3 hits). Callers: tools/approve-pr, tools/hand-merge-pr, tools/route-prs, tools/self-merge-pr, tests/test_approve_pr.sh, test_hand_merge_*.sh, test_guard_carry_ok.sh (13 files name `carry-pr-ok`). Tier S still needs the mirrored review until Phase 6.
- `claude-merge-sweep.service` and `.timer`, `run-merge-sweep.sh`: KEEP. The merger stays (plan).

## B. Reviewer tools

- `tools/review-worker-pr` (329): keep. Check: `git grep -l -e review-worker-pr origin/main` gives 41 files (self-merge-pr, route-cards-to-workers, route-prs, approve-pr, audit-manager-role, brief-manager-pr, protected-tier-p, test-modules.yml, 4 tests, 3 conf lines and wiki). Test tests/test_review_worker_pr.sh stays.
- `tools/run-deep-review` (97), `run-deep-review-agent` (6): keep, finding 3. Check: `git grep -l -e run-deep-review origin/main` gives 7 files; code callers are tests/test_run_deep_review.sh and tools/local-tests.d/tools-misc.conf only (a release tool, run by hand).
- `wiki/howto/review-worker-prs.md`: keep (rubric read by brief-manager-pr, line 96).

## C. Wake lines

- `modules/claude/continuous-work/wake-idle-claude.sh`: delete `review_wait()` (lines 114-139), the `is-new review` test and the `else` that calls it (lines 345-352), and the "Review queue" message. Check: `git grep -c -e review_wait origin/main` gives 2 files (the script, plus tests/test_assignment.py, which only mentions the name: look before editing). Test: modules/claude/continuous-work/tests/test_wake_idle_claude.sh cases R1 to R_n (`git grep -c "Review queue"` there) go with it; the file stays until pair 3. The heartbeat `review` list written by the router stays (the new reviewer reads it? check in the PR; if not, drop it as a separate card).
- README.md in the same folder: edit the review-wake lines.

## D. Installer and units

No unit is deleted by pair 2: `claude-merge-sweep.timer` stays, and no timer exists for the manager review. The installer lines (`install-continuous-work.sh`, `switch-claude-user.sh`, tests/test_install_units.sh) need no edit. The only installer lines that mention pair 2 files are the hook wiring below, which stays.

## E. Stay, and why

- `modules/claude/continuous-work/guard-manager-ok.py` (hooked at install-continuous-work.sh line 97; tests: tests/test_guard_manager_ok.sh, conf guard-manager-ok-1659). It denies an OK over a "changes" auto-review. The reviewer role may post the OK review (Phase 0 path), so the same wrong-OK risk exists. Protects: stays.
- `guard-protected-merge.py` (line 95, policy.json id `guard-protected-merge`; test test_guard_protected_merge.sh). Stops a hand merge of a protected PR without a valid OK. The plan keeps the mirrored review for exactly this hook. Stays until Phase 6.
- `deny-pipeline-actions.py` (line 101; conf deny-pipeline-actions-1597). Stops the manager session from hand merging or adding worker-ok. It does not depend on who reviews; the manager session still exists until Phase 6. Stays.
- `tools/approve-pr`, `tools/hand-merge-pr` (break-glass), `tools/grade-worker-pr`, `tools/self-merge-pr` and its 4 gates, `tools/build-merge-batch`: stay (the merger uses them).

## F. Proposed PRs

1. PR-a "Retire the old review wake": section C. About 80 lines of deletion plus test edits. Needs 3 clean days of `review`.
2. PR-b "Drop the `old` switch cases in the merger": section A. About 60 lines plus test edits. Own PR: a protected path.
3. Nothing else is deleted. Step 13's title ("Retire review and merge parts") should say "Retire the review wake and the old merger switch": it is about 150 lines, not a large delete.

Each PR runs `tools/run-local-tests` and greps its removed names (must be empty outside wiki history).

## Phases

No buildable steps here: this is a proposal list. The deletes are made by the PRs in section F.

## Open questions

1. Does the new reviewer read the router heartbeat `review` list? If not, the manager may drop it (own card).
2. Phase 6: when the mirrored OK review goes, the `.ok` code in A and the three guards go with it.
