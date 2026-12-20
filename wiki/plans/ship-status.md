# Plan: ship shows its progress and counts attempts (#188)
<!-- Index: Ship attempt counter and self-review (#188) || shipped with this change -->

Status: done 2026-12-11 (steps 1-3 built in 5d00346a). tools/ship was retired 2026-12-14 (decision 0056); step 4 (local phone-browser tests) was never built and is dropped with it. Audited 2026-12-16.

Ask (user, #188): during long ships the status kept showing the old task, so Claude looked stuck. Approved: (1) ship sets the status while it runs, (2) run the phone-browser tests locally first. For (3), the user wants the attempt count in the status, like "#25: shipping CI, 3rd attempt after browser error for x", and repeated failures should trigger a self-review on their own.

## Design
1. Status: `tools/ship` takes the first `#N` from the message. While it runs, it sets the task line through `record-claude-status.py --hand` (the hand-off slot, so my own task comes back with `--resume` at the end). Text: `#N: shipping, CI 2/5, attempt 3 (after: take-screenshots)`. It is updated at each step: checks, push, each finished workflow.
2. Attempts: `STATE_DIR/ship-attempts.json` maps issue -> {count, last failure}. Each ship of #N adds 1. A green CI resets it. The failure reason is the first failing check: a local check name, or the CI workflow/job name.
3. Self-review: at attempt 3 (and again at 5, 7, ...), ship appends a line to `STATE_DIR/self-review-due.md` and prints `SELF-REVIEW DUE`. The Stop hook shows that file and blocks stopping until I write a lesson or a process fix and delete the line. Same pattern as other Stop-hook gates.
4. Local phone-browser tests: separate step (needs a check whether the CI screenshot job can run here; maybe a new dependency, so rule 6 vetting first).

## Tests
- Fake gh: two failing ships of #N -> status says attempt 2 with the reason; the third ship writes self-review-due; a green ship resets the count and resumes the old task.
- A message with no #N: no status change, no count.
- Mutants: no reset on green; count not saved.

## Undo
Revert tools/ship and the hook; delete the two state files.
