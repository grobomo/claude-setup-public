# Lesson: check every CI job's status before a manual merge, not only the conclusions (#452)

Before merging PR 247 by hand I ran `gh pr view --json statusCheckRollup -q '[.statusCheckRollup[]|.conclusion]|unique|join(",")'` and saw `,SKIPPED,SUCCESS`. The leading empty value was the `continuous-work` job, still running (status IN_PROGRESS, conclusion empty). I merged anyway. It passed later, but the gate had not checked it.

Pattern: gate on `status`, then on `conclusion`. A running job has no conclusion, so a list of conclusions hides it.

Check: `gh pr checks N` prints `pending` for running jobs; or list `.status` and require every value to be COMPLETED before merging. `gh run watch RUN --exit-status` waits for one run and exits non-zero if it failed.
