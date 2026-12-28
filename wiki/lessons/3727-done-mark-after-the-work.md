# Lesson: mark a job done after its work, and make stdout line-buffered, so a killed run can be resumed (#3727)
Topics: workers shell-and-scripts

The router set the splits row to `done` before it filed the split's cards. The sqlite connection autocommits, so a pass killed mid-split (timeout sends SIGTERM) left a done row and lost the rest of the items. Moving the mark into a `finally` after the work keeps the row open on a kill (SIGTERM with the default handler skips `finally`), while a Python exception still closes it as before. The next pass re-reads the result; the titles already on the board drop as duplicates.

Two gotchas came with it:
- A side effect read the row state: `cap_left` counts a running row's k as "cards still to write", so the open row ate its own budget and nothing was filed. Exclude the row in progress. Check every reader of a state before moving when it is set.
- Python block-buffers stdout into a pipe, so a killed run lost the lines it had printed. `sys.stdout.reconfigure(line_buffering=True)` at the start of main keeps them.

Test: kill the run with `timeout` inside a stub that hangs on the second call (tests/test_route_split_cut_pass.sh).
