# UX check inventory
<!-- Index: UX check inventory (checks run on the live app by tools/snap-live-app, #647) -->

One line per check on the live comms-app. `tools/snap-live-app` opens the live app at 390x844 (a phone), saves a PNG and runs the **DOM** checks below; a failed check opens one card (label `ux`) titled "UX check failed: NAME (live app)" (no second card while the first is open). **Eyeball** checks are for the manager to look at in the PNG (Saw: line). Grow this list: when a screenshot shows an inconsistency, add a line here and, if a rule can say it, a check in the tool. The test `modules/comms-app/tests/test_snap_live_app.py` keeps this list and the tool's checks equal (decision 0075).

How often: every 6 h, and every 30 min while a card with the label `ux` sits in Verify. The newest 20 PNGs stay in `~/.local/share/claude-setup/ux-snaps/` (state dir, not the repo).

| Check name | Rule | Tested by |
|---|---|---|
| `board-loaded` | the page shows at least one board row (Now, pinned or list) within `SNAP_LOAD_SECS` (default 20 s); the tool waits for it instead of a fixed pause, and on a timeout fails with "no rows after N s" and still saves the PNG (#919)  When it fails, only this card is filed: the other checks are listed in it as "not run: board did not load" and page errors are folded in (#942) | DOM |
| `block-has-card` | every Claude block in Now (a worker that is working) has its card row directly under it, incl. the Manager (#626) | DOM |
| `same-style` | same element = same style: every worker block and card row has a worker color (a missing style is transparent) and all workers share size, padding, border; local and remote workers alike (claude5 is black on purpose, #647) | DOM |
| `now-why-line` | a Now card whose worker is not running it has a why-line directly above it, in the worker's color, saying exactly one of: "WORKER: PR N waiting for review" (or "the manager's OK"), "WORKER: waiting to start", "WORKER: idle since HH:MM", optionally followed by " (reason)" (#650, #658, #812, #933) | DOM |
| `counts-match` | the number in a group header equals the card rows (li) shown under it; why-lines and worker blocks are not rows (#643, #932) | DOM |
| `sticky-bars` | scrolled to the bottom, the title bar is still at the top and the search bar is not under it (#641) | DOM |
| `no-text-overlap` | neighbouring rows in Now, pinned and the list do not overlap | DOM |
| `fits-390` | no sideways scroll at 390 px, nothing sticks out on the right (38 columns of text fit) | DOM |
| `no-empty-gaps` | no gap over 24 px between blocks and rows in Now | DOM |
| `page-errors` | while the page loads and settles (2.5 s): no script error, no console error, no GET answered 400 or more, no GET that failed (#848) | events |
| `alarm-honest` | a worker free, p0-standby or pinned for 10 min or more in the router's tick log (router-worker-ticks.jsonl) makes the status chip read "Alarm N"; "Alarm OK" then fails and raises pain idle_with_work once per run; such idle also makes the tool due every 30 min (#3517) | ticks + DOM |
| (not a check yet) | colors readable in dark mode; icons the same size; wording the same for the same thing | eyeball |

Not covered: the app behind its login step needs `SNAP_COOKIE_FILE` (see the tool header).
