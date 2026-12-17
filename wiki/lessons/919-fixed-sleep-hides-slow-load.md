# Lesson: a fixed sleep lets checks pass on an empty page when the load is slow (#919)

snap-live-app paused a fixed 2.5 s after page.goto, then ran its UX checks. When /api/list was slow, the board had no rows yet, and checks about rows had nothing to fail on: the run was green on an empty page.

Fix: wait for the thing you check (the first board row, with a limit, SNAP_LOAD_SECS), and when it never shows up, fail with its own check ("no rows after N s") and still save the PNG. A sleep is a guess about speed; a wait on the element is a fact.

Check: `python3 -I modules/comms-app/tests/test_snap_live_app.py` (T9 tests: late rows pass, no rows fails), and `tools/run-mutation` putting back `wait_for_timeout(2500)` must fail T9y.
