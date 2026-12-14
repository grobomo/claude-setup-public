# Lesson: a Playwright route handler should not wait on the network; fetch the real data once, before page.route (#378)

The comms-app screenshot test faked "GitHub now lists the comment" with a handler that called `route.fetch()` (ask the real server), edited the JSON, then `route.fulfill()`. The app polls the issue every 800 ms and the test unroutes when a step ends. The failure, `Route is already handled!`, came from inside that handler; the likely cause (not proven: it never reproduced) is that the request was finished another way while the handler sat in `route.fetch()`, so its late `fulfill()` hit a handled route. It happened once in many runs (CI run 49291787379, PR 139) and not in two reruns: a timing race, not a logic bug.

Fix: `tests/lib/issue_route.py` fetches the JSON once with `page.request.get()` (same URL the app uses, including `?show=`), then the handler only edits a deep copy and fulfills. Nothing in it waits, so there is no window for the race.

Two side lessons:
- Cached data needs a fresh copy per request (`copy.deepcopy`), or each poll stacks the edit on the last one (a second fake comment, then a third).
- A browser-only test can still get a fast local test: put the logic in a small module and drive it with fake `page`/`route` objects (`tests/test_issue_route.py`). A fake `route.fetch()` that raises proves the handler never calls it.

Check: `grep -n "fetch()" modules/comms-app/tests/take-screenshots.py` lists every handler that still waits on the server (the `/api/list*` ones remain, see the PR for #378).
