# Lesson: a browser check that reads state "150 ms after the tap" measures the server's speed, not the app; read in the tap's own tick, and time held replies from the tap (#867)

Story: on a busy server (load 4 on 2 CPUs) the local comms-app browser check failed "refresh drop" and "#196b rows in view not all falling" while CI passed (#867). Both checks measured the drop animation against wall-clock time:
- "refresh drop" tapped Refresh, waited 150 ms, then read the row delays. On a slow server the list reply could arrive first and run `drop(t)` again with a large `g` (time since the tap); `drop()` rightly skips rows that already landed, so the check saw no falling rows.
- #196b held the list reply "250 ms after the server answered". A server that takes 500 ms makes the reply land 750 ms after the tap, past the 400 ms window, so again rows were rightly skipped.

The app was correct both times; the tests depended on server speed.

Fix pattern:
- Do the action and the read in ONE `page.evaluate` (click via `el.click()`, then read). Nothing else can run in between: JavaScript runs one task at a time.
- When a test needs a reply to land at a given time after the tap, fetch the data first, then hand it to the app at `tap + N ms` (`setTimeout(..., Math.max(0, tap + N - performance.now()))`). Hold any background poll of the same URL meanwhile, or it may redraw early.
- Raising a timeout would only hide this: the wait was not too short, it measured the wrong thing.

Check: `grep -n '#867' modules/comms-app/tests/take-screenshots.py` shows both reads; run `tools/check-comms-app-browser` while `stress-ng --cpu 2` runs and expect no "refresh drop" or "#196b rows in view" FAIL.
