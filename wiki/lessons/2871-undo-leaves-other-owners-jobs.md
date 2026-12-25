# Lesson: an undo must not turn off a job that another installer owns (#2871)
Topics: deploy-and-services systemd
<!-- Index: Lesson 2871: undo leaves other owners' jobs || continuous-work undo kept claude-usage-report on -->

- Wrong: `install-continuous-work.sh undo` turned off every job folded into weekly-report (#2868), so undoing continuous-work silently stopped the weekly usage report, which the weekly-report installer owns.
- Rule: an undo removes only what its own install created. A job handed over to another installer stays on; the user turns it off with that installer (`install-weekly-report.sh --off NAME`).
- Test: after undo, check the exact set of files left (named, no `grep -v`), and add a mutation (a stray file) that proves the check can fail.
