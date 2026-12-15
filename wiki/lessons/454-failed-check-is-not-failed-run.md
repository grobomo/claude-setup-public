# Lesson: in gsu, only a gsu-check may fail without ending the run (#454)

To run many cards in one plan, each card's steps are one `gsu-check A && B`, followed by `gsu-if-ok` / `gsu-if-fail` `echo` lines. A failing `gsu-if-*` step ends the whole run; a failing check only sets the gate. I proved it by cutting `run_steps` and `run_one` out of the real tool and running the plan unprivileged in the test.

Also: if gsu is stopped after a check and before its echo line, the card ran but has no result. The audit calls that "unknown", never "not run".

Check: `bash tests/test_approval_queue.sh` (tests 5, 6, 10).
