# Lesson: a check that reads "150 ms after the tap" measures the server, not the app; read in the tap's own tick (#867)

Story: on a busy server (load 4 on 2 CPUs) the local comms-app browser check failed "refresh drop" and "#196b rows in view not all falling" while CI passed (#867). Both checks measured the drop animation against wall-clock time:
- "refresh drop" tapped Refresh, waited 150 ms, then read the row delays. On a slow server the list reply could arrive first and run `drop(t)` again with a large `g` (time since the tap); `drop()` rightly skips rows that already landed, so the check saw no falling rows.
- #196b held the list reply "250 ms after the server answered". A server that takes 500 ms makes the reply land 750 ms after the tap, past the 400 ms window, so again rows were rightly skipped.

The app was correct both times; the tests depended on server speed.

Fix pattern:
- Do the action and the read in ONE `page.evaluate` (click via `el.click()`, then read). Nothing else can run in between: JavaScript runs one task at a time.
- When a test needs a reply to land N ms after the tap, fetch the data first, then hand it to the app at tap + N ms (below). Hold any background poll of the same URL meanwhile, or it may redraw early.
- Raising a timeout would only hide this: the wait was not too short, it measured the wrong thing.

```
// reply r lands N ms after the tap
const wait = Math.max(0,
  tapAt + N - performance.now());
setTimeout(() => give(r), wait);
```

Same trap in a route: the #643 Now-count fixture answered the tap's `api/list?fresh=1` with `route.fetch()`, so the reply waited on the server. Loaded, it landed after 400 ms; the 2nd `drop()` cleared every `drop` class and skipped all rows, and "#643 fixture missed the drop path" failed. Fix: fetch the data once before `page.route`, answer every request from that copy (`tests/lib/now_route.py`, pinned by `test_now_route.py`). A route handler that fetches is a server-speed wait too.

Status: not yet run in a browser by the worker: the local check cannot start in this account (#694). The reasoning was checked against app.js (`load(1)` calls `drop(t)` synchronously in the Refresh click), the #643 fixture is pinned by `test_now_route.py` (2 mutants caught), and the loaded browser run is still open.

Check (expect no "refresh drop" or "#196b rows in view" FAIL line):

```
F=modules/comms-app/tests
grep -n '#867' $F/take-screenshots.py
stress-ng --cpu 2 &
tools/check-comms-app-browser
kill %1
```
