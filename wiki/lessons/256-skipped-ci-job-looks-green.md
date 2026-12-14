# Lesson: a skipped CI job looks green, so a job filter must fail open (#256)

When I gated test-modules jobs on "did this job's files change", the dangerous bug is not running too much but skipping a job that should have run: GitHub shows a skipped job as passing, so nobody notices. My first draft piped the selector into `tee`; if the selector had printed nothing, the pipeline still exited 0 (tee's status) and every job would have skipped. Fixed by checking the output's shape and falling back to "run all", and by gating with `!cancelled() && (needs.changes.result != 'success' || ...)` so a failed selector also runs everything.

Check: for any filter that skips work, ask "what happens if the filter breaks?" The answer must be "everything runs".
