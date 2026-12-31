# Plan: live view of every agent's browser (#3854)
<!-- Index: Live view of all agent browsers (#3854) || phases planned, 1 built (#3918) -->

Status: phase 1 (helper) built in #3918; phases 3-6 extended in #4436. Builds on [browser-live-view.md](browser-live-view.md) (one browser, one frame).

## Goal
The user sees a live, view-only picture of any browser an agent uses, on the phone, and can switch between agents. Phone width: see wiki/ux-principles.md.

## Design
Each browsing run calls `live_session.start(agent, card)` (modules/browsing/live_session.py). That makes one folder per session under the state dir with `meta.json` (agent, card, start time, ended) and `live.jpg`, written atomically so a reader never sees half a file. `end()` marks the session ended, also at exit. A reader needs only the folders: no server state, no input path, so view-only by construction.

## Phases
One card per phase (decision 0300). Phase 1 is built; the rest are unfiled until the manager files them.

1. Helper: live_session.py and its test (#3918). Done.
2. Launchers call the helper and write frames: tools/run-app-flow, tools/snap-live-app, modules/console-runner/pw_driver.py, the ux-walker role agent, take-app-page-shots.py, capture-pages-over-cdp.py. One card each. Test: each launcher's test checks that a session folder with `live.jpg` appears.
3. Thumbnail grid in comms-app (the user's design, #4436). Files: the `/live` page in modules/comms-app and its test in modules/comms-app/tests. Waits for the open comms-app PR (#3912).
   - A grid of small thumbnails, one per agent. An idle agent shows a black tile with a "no browser" icon.
   - A tap opens that agent's frame full screen, with an X at the top left. View-only: no input path.
   - With exactly one active session the grid still shows; the tap opens it.
   - UX rules used (wiki/ux-principles.md): Phone first (44 px tap targets, the X included); "A mode says so and has a way out" (#384: the full-screen view names the agent and has a visible exit); "A dialog owns the screen" (#972: no "?" button over the full-screen view); "A remove button on a thumbnail stays off its center" (#512: thumbnail minimum 64 px, gap at least the X overhang); "Tokens only" (#217: colors and radii from tokens); "An idle reason must not contradict what the user sees elsewhere" (#938: the idle tile agrees with the worker status).
   - Test: a browser test at 390 px (take-screenshots.py style): grid shows N tiles, idle tile is black, a tap opens full screen, the X is 44 px at the top left, the X returns to the grid, no input element exists. Mutation: remove the X; the test must fail.
4. Per-role URL allow list, enforced by the OS. Files: one list per role under modules/browsing/allow/ROLE.txt (new), a filtering proxy per worker (one local proxy process per worker user, listening on a per-worker port, allowing only hosts on that role's list), and a per-user egress firewall rule (nftables `meta skuid` match) that drops all outbound traffic of the worker user except to its proxy. The firewall rule is what enforces; browser flags such as `--proxy-server` only point at the proxy and are never the guard. The first list for every role allows only this app (the comms-app address). Blocked requests are logged (time, worker, host, no query string). Needs sudo for the firewall step: a gsu step with a written sudo plan, so that card goes under "Needs the manager". Test: from a worker user, a request to the app succeeds and one to any other host is refused by the firewall even with the proxy bypassed (`--no-proxy-server`); the refusal is in the log. Mutation: delete the firewall rule; the bypass test must fail.
5. Memory: browser checks are skipped today for RAM (#636, PR 3890: "MemAvailable 608 MB < 800 MB"). Files: a report under wiki/reports/ and, if it wins, changes to tools/snap-live-app. Measure on this host: `free -m` idle and with N browsers, RSS per browser (`ps -o rss`), and the same on another VPS. Compare (a) a shared browser pool with a queue (N slots, runs wait for a slot) against (b) running browser checks on another VPS. Pick by the measured numbers: wait time, RAM headroom, cost, and what a second host adds (network hop, a second login). Test: the report holds the numbers and a script that reproduces them; the chosen option's test shows a skipped run now waits or moves, not skips.
6. Profiles: each worker gets its own browser profile directory (`--user-data-dir` under the worker's own state dir, mode 0700), created fresh per worker, with no shared cookies and no shared logins. Files: the launchers from phase 2 and modules/browsing/live_session.py (profile path helper). Test: two workers' profiles differ, a cookie set by one is absent in the other, and a profile path outside the worker's dir is refused. Mutation: point both at one dir; the test must fail.

Order: 1, 2, then 3 and 4 and 6 in any order (4 needs a sudo window), 5 before any pool is built.

## Not in scope
Login taps (see browser-live-view.md). Cleaning old session folders (add in phase 3 if the list grows). Clicking or typing in a browser: the view stays read-only.
