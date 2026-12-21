# Retire list: Phase 5 pair 1 (replies and reports) (#1905)
<!-- Index: Retire list, Phase 5 pair 1 || exact files, units, tests of the old replies and reports path, with a PR split (part of #1728) -->
Topics: board-and-github workers testing

Status: proposed, for step 9 of wiki/plans/rebuild-phase-5.md (delete pair 1). Nothing is deleted here. Every path below was checked with `git ls-files` on origin/main on 2026-12-21; the "who references it" lines are `git grep -l` output, shortened.

Key to the "safe" line: yes = delete once `tools/cutover replies` says `new` and 3 clean days passed. no = keep, or a prior step is needed. wait = an open PR or card (#1878) still edits the file: do not touch before it merges.

## Findings that change the plan

1. `run-secretary.sh` does more than reply: each 2 min it runs `secretary collect`, `board qa-close`, `secretary relay` and the L2 triage (`triage-issue-with-l1`). The plan keeps `collect` running after cut-over (ingest reads its queue) and `relay` sends replies the hub never writes. So `secretary.timer` is NOT safe to delete until collect, relay, qa-close and L2 each have a new home or are retired by their own decision. Proposed: delete only after a step "move collect and relay into the hub" (a new card), else keep the unit and delete only its qa-notes and reply parts.
2. `modules/monitoring/heartbeat/check-heartbeat.py` raises `secretary-down` from `secretary-last-ok`, which only `run-secretary.sh` writes. Deleting the script without changing that check files a false alert.
3. `queue-ask.timer` serves the approval queue (`tools/approval-queue queue-ask`, `tools/board`, `tools/desk-quickfix`), not replies. Plan step 8 asked to check: it is NOT reply-only, so keep it.
4. The report units are not all in one place: `qa-notes` and `github-review` are own timers; the weekly note and digest run under the shared `weekly-report.timer`; `ci-health.timer` stays (see below). `modules/phase5/report-tasks.json` is the list the new path reads: its "timer" names must match what is deleted.
5. Unit and installer lines live in `install-continuous-work.sh` (lines for `claude-wake secretary github-review ... queue-ask` in the install and the undo loops) and `switch-claude-user.sh` (`UNITS=`): both need edits, and `tests/test_install_units.sh` asserts them.

## A. Reply path

- `modules/claude/continuous-work/run-secretary.sh` (98 lines). Refs: README.md, secretary.service, tests/test_run_secretary.sh, modules/l1-support/README.md, tools/secretary, tools/write-qa-notes. Test goes with it: tests/test_run_secretary.sh (130). Safe: no, see finding 1.
- `modules/claude/continuous-work/secretary.service` and `secretary.timer` (10, 11). Refs: README.md, install-continuous-work.sh, switch-claude-user.sh, check-heartbeat.py. Test: the 3 asserts in tests/test_install_units.sh change (units list). Safe: no, as run-secretary.sh.
- `modules/claude/continuous-work/wake-idle-claude.sh` (435), reply-wake part only (the `RNEW` code from #1878). Refs: README.md, claude-wake.service, claude-route-now.service, install-continuous-work.sh, keep-working-on-stop.py, remind-secretary-midturn.py, show-session-facts.sh, tools (route-*, check-queued-cards, retarget-stacked-prs: comments). Tests: tests/test_wake_idle_claude.sh stays (the file stays until pair 3), tests/test_wake_replies_cutover.sh goes with the reply code. Safe: wait for #1878. The file itself stays until pair 3.
- The idle flag for replies (written by the wake script and read by `show-session-facts.sh`, `keep-working-on-stop.py`). Safe: wait for #1878; name the exact flag file in the delete PR (grep `idle` there first).
- `modules/claude/continuous-work/remind-secretary-midturn.py` (hook that reminds the manager of the secretary queue). Refs: README.md, install-continuous-work.sh, test_remind_secretary_midturn.sh, tests/plain-writes-todo.txt. Test goes with it. Safe: yes after cut-over (the manager session gets no items); but it also serves break-glass use, so decide with Phase 6: proposed no, keep.
- Kept by the plan: `tools/secretary`, `tools/check-claims`, their tests (tests/test_secretary*.sh, tests/test_secretary_cutover.sh).

## B. Report path

- `tools/write-qa-notes` (570) with `qa-notes.service` and `qa-notes.timer`. Refs: README.md, install-continuous-work.sh, tests/test_install_units.sh, tests/test_run_secretary.sh, tests/test_write_qa_notes.py, tests/test_card_repo_resolver_misc.sh, tests/test_automated_notes_gate.sh, tests/plain-writes-todo.txt, report-tasks.json. Tests: test_write_qa_notes.py goes; the others edit one line. Safe: yes, when the reporter task `qa-notes` has run clean 3 days.
- `github-review.service` and `github-review.timer` (run `tools/secretary review-due`), plus `tools/github-review-report` (182) and tests/test_github_review_report.sh. Refs: .github/workflows/test-modules.yml, tests/test_secretary.sh, tools/secretary, tools/local-tests.d/router.conf, report-tasks.json, install-continuous-work.sh, switch-claude-user.sh. Safe: unit yes; `review-due` in `tools/secretary` stays (kept file), so the report tool and its test stay if the reporter task calls them: check report-tasks.json (it does: ref `tools/github-review-report`), so keep the tool, delete only the unit.
- `modules/claude/continuous-work/run-weekly-process-note.sh` (38), `tools/draft-weekly-process-note`, tests/test_run_weekly_process_note.sh, tests/test_draft_weekly_process_note.sh. Refs: run-weekly-report.py, tests/test_weekly_report.sh, tests/test_wake_replies_cutover.sh. Safe: wait for #1878 (it edits run-weekly-process-note.sh). The job is a part of `weekly-report.timer` (#1864): delete the job line in install-continuous-work.sh, not the timer.
- `tools/post-major-digest` (439), `tools/major_digest_rules.py`, `modules/claude/major-digest/`. Refs: run-weekly-report.py, tests/claim-gate-posters.txt, tests/test_machine_posters_voice.sh, local-tests.d/major-digest-1153.conf, machine-posters-voice-1823.conf. Is it in report-tasks.json? No. Safe: no: no reporter task replaces it. Add one first (a gap in step 6 or 8).
- `tools/report-*` (12 code-only tools). Each has its own test (tests/test_report_*.sh) and local-tests.d line, and report-tasks.json names them as `ref`: the new path runs them. Safe: no, they are the new path. Keep. The only part to retire is the old caller (`weekly-report`, `daily-reflection`, `comms-app`), which stays for other reasons.
- `ci-health.timer`, `run-ci-health.sh`. In report-tasks.json as "timer": ci-health.timer. Safe: no, keep until the reporter task is live and measured; own card.

## C. Proposed PRs (about 400 lines each, deletes count as lines)

1. PR-a "Retire the qa-notes unit and tool" (about 700 lines, mostly deletion: write-qa-notes 570 + unit 2 files + test_write_qa_notes.py; edits in install-continuous-work.sh, switch-claude-user.sh, test_install_units.sh, README). Needs: 3 clean days of `replies`, reporter `qa-notes` live. Split in two if the test file is large: tool and test first, unit lines after.
2. PR-b "Retire the github-review unit": 2 unit files, installer and test_install_units lines. About 60 lines.
3. PR-c "Retire reply wake and weekly note": the #1878 files (wake-idle-claude.sh reply part, run-weekly-process-note.sh, draft-weekly-process-note, 3 tests). About 400 lines. After #1878 merges.
4. PR-d "Retire run-secretary and secretary.timer": only after the collect/relay/L2 move (finding 1) and the heartbeat check change (finding 2). About 300 lines.
5. PR-e "Inventory and docs": wiki/inventory/projects.md, continuous-work README. About 50 lines. Put in each PR above, not alone, so no PR leaves a stale line.
6. Left out, own cards: post-major-digest (needs a reporter task), ci-health, remind-secretary-midturn (Phase 6).

Each delete PR runs `tools/run-local-tests` and greps its removed names across the repo (must be empty outside wiki history). The user units are removed on the server by the manager (gsu run, changelog row), as step 9 says.

## Phases

No buildable steps here: this is a proposal list. The deletes are made by the PRs in section C, filed after approval.

## Open questions

1. Does the hub take over `collect` and `relay`? Without it PR-d cannot happen (finding 1).
2. Does the digest get a reporter task, or is it retired with the manager session?
