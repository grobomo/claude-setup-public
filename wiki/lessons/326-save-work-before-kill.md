# Lesson: a stop that kills work must save it first, and a failed save must never block the stop (#326)

A stop-all test killed a worker 2 minutes into a card with nothing pushed: the work was lost. Fix: before the kill, run as the worker one small tool (tools/save-worker-wip): WIP commit and plain push of its own branch, 20 s limit. Design rules that came out of it:
- Only touch a branch named exactly WORKER/CARD-*. A prefix check without the trailing "-" would match card 26 for card 260.
- Never force-push, never open a PR: a WIP branch is a safety copy, the next run continues from it.
- The save is best effort: any error or timeout becomes a "NOT SAVED" journal line, and the stop still happens. The save step catches its own errors so one broken checkout cannot keep a worker alive.
- A status file that the next action overwrites is not a record. Append one line per event to the journal (claude-work.log).
- Auto-commit tracked files only (`git add -u`), never `git add -A`: untracked files may hold secrets or private data and would reach a public branch before any review. Report how many were left ("N untracked not saved").
- Test git with a real local bare repo as the "remote" (fast, no stubs to drift); break the push by pointing origin at a missing path.

Check: tests/test_save_worker_wip.sh; mutations (skip push, any branch, stop before save, errors propagate) each fail a test.
