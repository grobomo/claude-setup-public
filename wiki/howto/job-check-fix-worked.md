# Job: check-fix-worked
<!-- Index: Job: check-fix-worked || daily check that a merged prevention card's proof signal held (#4859) -->

What: `tools/check-fix-worked` (code: tools/fix_worked.py) reads closed cards whose body has a `Proof signal:` line (the SIG pattern of tools/rca_system.py), closed 3 to 14 days ago. It posts one note per card (marker `<!-- fix-worked -->`, so never twice): pass, miss or unchecked.

Write a signal the job can run: put one check in backticks, one of `bash tests/X.sh`, `python3 -I tests/X.py`, `grep -q TEXT FILE`, `test -f FILE`. It runs with no shell, 55 s limit. Exit 0 is pass. Anything else is a miss: the card is put back in Queued by `tools/board move N Queued` (the existing mover; the job never edits the board itself). A signal with no such check is noted "unchecked" and not requeued.

Why: #4250 merged but 15 planner ticks still failed and nothing noticed (dl-d30b9b5b, part of #1728).

Run: `tools/check-fix-worked --dry-run` lists verdicts and writes nothing. Schedule it once a day. If a note or requeue fails, the next run retries (a card is marked only by a posted note).
Test: `bash tests/test_check_fix_worked.sh`.
