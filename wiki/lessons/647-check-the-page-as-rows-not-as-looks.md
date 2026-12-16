# Lesson: write a UX inconsistency as a DOM rule, then let a timer look (#647)

A UX flaw the user finds by eye ("the Manager block has no card under it") is usually a rule about the DOM: every block of kind A is followed by a row of kind B. Written as a rule it can be checked on the live page every few hours, with no model reading screenshots. The same card showed two traps: a worker with no CSS rule (claude5) is not "plain", it is transparent, so the rule "every worker has a color" finds missing styles that look like a choice; and a check list kept in a wiki page drifts from the code unless a test compares the two.

Also: this server has no Chrome or Playwright, so the browser part runs in CI only; keep the decisions (when to run, dedup, retention) in plain Python so they are tested here.

Check: `python3 -I modules/comms-app/tests/test_snap_live_app.py` (the browser tests skip when Playwright is missing).
