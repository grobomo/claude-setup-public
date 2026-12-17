# Lesson: automation that files its own work needs a cadence record and a one-per-run cap (#953)

Filing "standing work" when workers starve could flood the board if each router tick filed again. Two guards: a state file of when each job was last filed (skip within its cadence, written only after the board add succeeded), and at most one card per run. Gate the call too: only when starved and nothing worker-ok is Queued.

Check: `bash tests/test_file_standing_card.sh` (F4, F5 cover cadence and the cap).
