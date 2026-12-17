# Lesson: when the local browser cannot run, the CI screenshot artifact is a real source for a UX walk (#950)

The browser check skipped here (#694), but `gh run download RUN_ID -D NEW_EMPTY_DIR` of the latest successful `take-screenshots` run gave 200+ real PNGs. Limits to state in the report: the CI width (390 px) may differ from the card's (375 px), and still images show no timing. Mark any size read off a picture as unverified.

Check: `gh run list --workflow take-screenshots --status success --limit 1` prints a run id.
