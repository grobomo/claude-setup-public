# Lesson: a setting applied only at first run never reaches existing accounts; run it daily and check the effect (#4360)
Topics: workers testing

A cap added to prepare-claude-first-run.sh (#4150) applied to new accounts only; the manager account kept 896 MB of old transcripts. The deploy live check only did `test -f` on the script, so it passed. Rules: a per-account setting needs a recurring runner (cleanups job, or run-worker-start-prep for accounts without the timer); an idempotent script is safe to repeat. A live check should test the effect (the key, no old files), not that the file exists.
Check: tests/test_cleanups_transcript_retention.sh.
