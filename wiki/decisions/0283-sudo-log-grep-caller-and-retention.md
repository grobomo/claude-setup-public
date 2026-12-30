# 0283: sudo.log grep records: fix the caller first; B, C, D, E wait for a yes
<!-- Index: 0283: sudo.log grep records || RCA 0041, #4083, #4069 -->
Topics: security deploy-and-services

Status: accepted 2026-12-29 (manager, on merge of PR 3671); was proposed 2026-12-29 (worker, card #4083; the manager accepts on merge). Supersedes nothing. Builds on decision 0040.

## Context
[RCA 0041](../rca/0041-sudo-log-fills-root.md): sudo.log grows about 1.27 GB/h, 97% `/bin/grep` records, so `rotate 7` keeps about 7 h of the audit (decision 0040) against the 90 days the user wants. PR 3651 added a parent x argv-length section to the summary. The caller was then named from a static search of tests/: tests/test_no_orphan_tests.sh (fixed in #4091, 1396 greps of 53600 bytes argv per run). #4083 fixes the same pattern in tests/test_pain_tests_mapped.sh. Worker accounts cannot read sudo.log, so the measured after-size needs root data.

## Options
- A. Fix the caller so grep gets a short argv. No sudoers change, no audit loss. Chosen, as soon as the data names the caller.
- B. `!log_subcmds` for grep in sudoers. A blind spot in the 0040 audit. Needs the user's yes.
- C. Cut argv in the log. sudo has no such option (`loglinelen` only wraps, sudoers(5)). Not possible.
- D. `rotate 90` days. About 3 TB at this rate. No.
- E. Compress and keep (gzip about 11x): about 270 GB for 90 days at this rate. Only after A.

## Choice
A, done for the named callers. The one root step needed is read-only: refresh the summary (wiki/queue/4083.steps, the user's yes in Pending approval). Nothing else waits on it; no sudoers file or rotation setting is edited by this change. After the run, the manager reads the new section and pastes the parent x argv rows into the follow-up card (workers cannot read the file); a worker then names the caller from those rows and opens the fix PR (card stays open until then).
B stays unapplied unless A cannot shorten the argv. If the user says yes to B, the change is one sudoers drop-in line `Defaults!/bin/grep !log_subcmds` for worker accounts, written by a new pinned gsu step; not prepared here. C is dropped, D is rejected on numbers. E is revisited after A, with the measured post-fix rate.

## Before and after
Before: about 1.27 GB/h, about 7 h kept. After: not measurable until the caller is fixed; the hourly copy size is in the summary's per-hour section, to be pasted into the fix PR.
