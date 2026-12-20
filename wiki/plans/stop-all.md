# Plan: Stop all button (#250)
<!-- Index: Stop all button (#250) || one tap stops every Claude; Resume to restart -->

Status: done 2026-12-15 (tools/stop-all-claude, save-worker-wip, STOP-ALL checks in starters and router, /api/stop-all and /api/resume, red button; remote workers #470). Audited 2026-12-16. Was: reviewed 2026-12-13 by a fresh subagent (10 findings, folded in below). The user approved the idea and the order (thumbs-up on #250: build after #262 step 1).

## Goal
One red "Stop all" button in the todo app. One tap (plus a confirm) stops all Claude work on the server, and nothing starts again until the user taps "Resume".

## What exists (checked 2026-12-13)
- `tools/route-cards-to-workers --stop-all`: stops every worker, removes their status lines, frees all rows.
- The router runs only from claude-wake (wake-idle-claude.sh) when `ROUTE_ENABLED=1` (claude-wake.env).
- My session: tmux session "work", started by claude-work.timer (every 5 min, watchdog) via start-claude-work.sh. claude-wake.timer (2 min) nudges me when idle.
- comms-app POST routes check the token (api/reply etc.).

## Design
1. One switch file: `~/.local/state/claude-setup/STOP-ALL` (who, when). It never expires. Not the same as the existing `PAUSE` file (start-claude-work.sh, expires after 60 min, used by maintenance); maintenance never touches STOP-ALL.
2. Every starter checks it first and exits 0 with a log line:
   - wake-idle-claude.sh, at the very top (before the board refresh: no GitHub points spent);
   - start-claude-work.sh (also covers restart-claude-work.sh's delayed start);
   - route-start (the real choke point) and assign() in the router, checked again before each start;
   - run-secretary.sh: keeps collecting items, but skips L1 (`claude -p`);
   - run-daily-reflection.py: exits early;
   - comms-app /api/chat: 503 "paused".
3. `tools/stop-all-claude` (new, verb first):
   - write the STOP-ALL file;
   - `route-cards-to-workers --stop-all`, waiting for its flock (up to 150 s; a wake run may hold it), then check that no `as-worker ... route-N` leader is left; fail loudly if one is;
   - stop my session: `tmux kill-session -t work`, then stop the claude-unattended scope (kill-session leaves its processes holding the lock), then check that the lock is free;
   - write the result to a status file and print it.
   `tools/stop-all-claude --resume`: remove the file, clear ALERT-claude-work, add a "resume" line to claude-work.starts that does not count toward MAX_STARTS, start claude-work.service once.
4. comms-app: `POST /api/stop-all` and `/api/resume` (added to the do_POST allowlist; token check as for api/reply) start the tool detached and return 202 (the service has MemoryMax=60M; no waiting in the handler). The page reads the paused state from the status data. The token is in the page HTML, so anyone with the page can stop everything: accepted (same as replying). The UI shows a red button in the status area; confirm dialog "Stop every Claude now?". While paused the status area says "Paused since HH:MM" and the button becomes "Resume".
5. Status: the status block shows the paused line, so the phone view tells the truth.

## Tests (each with a mutant)
- each starter exits early when the file exists (wake before board refresh, start, route-start, assign mid-run, L1, reflection, chat) and runs normally when it does not;
- stop-all while the router lock is held: waits, then stops; a leftover leader -> exit 1;
- resume after 5 stop/resume cycles still starts (MAX_STARTS not hit);
- stop-all with fake tmux and fake router: order is file first, then workers, then me (so nothing restarts in between);
- resume removes the file and starts the session once;
- api: no token -> 403; with token -> tool called; UI has a confirm before the POST;
- screenshot in CI: red button, the confirm, the paused state.

## Undo
Remove the tool, the API routes and the button; the starters ignore a missing file, so they need no change back. Delete the STOP-ALL file if present.

## Ship
A running ship (pgrep `tools/ship`) is not killed: killing it can leave things half-published. It runs from my session, so stopping the scope ends it; therefore stop-all stops the workers at once, but waits up to 10 min for a running ship before stopping my session (status shows "ship finishing"). The STOP-ALL file already blocks any new work meanwhile. Resume refuses while a ship runs.

## Save work before the kill (#326)
`route-cards-to-workers --stop-all` first runs `tools/save-worker-wip WORKER CARD` for each running worker (as the worker, 20 s limit): uncommitted changes to tracked files on WORKER/CARD-* (untracked files are never added; the output line counts them) become a commit "WIP (stop-all)", and unpushed commits are pushed (plain push, no PR). A failure or timeout is logged and the worker is stopped anyway. The router and stop-all-claude append every stop, per-worker result and resume to claude-work.log. Open point: the worker must be allowed to push with its own credentials (same as in a normal run).
