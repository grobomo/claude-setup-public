# Lesson: a regression scenario proves nothing until it also fails on a model of the old bug (#1792)
Topics: testing

A scenario that passes on the new system may just test the happy path. For #1792 each RCA scenario has an `old-model/model.py` (a 30-line server that does what the RCA record says the old system did), and the test wants exit 1 there. Writing it found a real gap at once: `expect.json` did not substitute saved values (`{b.id}`), so the check could not name the lease it wanted.

Same idea for fault injection: the in-memory stub must FAIL the kill scenario. If it passed, the `kill` verb would not really restart anything.
