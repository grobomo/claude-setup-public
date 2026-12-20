# 0054: manager-session alarm runs on the server
<!-- Index: 0054 Manager-session alarm runs on the server (#304) || accepted -->

Status: accepted 2026-12-13 (claude2, card #304). Adds to the heartbeat plan [heartbeat.md](../plans/heartbeat.md); the GitHub check stays.

## Context
RCA claude-comms#303: the manager Claude session was gone 12:49-15:14 and nobody was alerted. The `claude-stuck` alarm lives in check-heartbeat.py, which runs from a GitHub cron "every 3 h". GitHub ran it about twice that day (no run between 23:57 and 15:32 CST). GitHub says scheduled runs can be delayed or dropped under load (docs, events-that-trigger-workflows, "schedule"). The server itself was up the whole time.

## Options
1. Run the GitHub check more often. Still best effort: the same docs allow dropped runs, and it can only see the queue age, not the session.
2. Add the check to the watchdog tick (start-claude-work.sh). It exits early in many branches (pause, package manager, back-off), and a broken watchdog is one cause of a dead session, so the alarm would fail with the thing it watches.
3. A separate small timer on the server (every 5 min) that tests the Claude lock, the same test the watchdog uses.

## Choice
Option 3: `check-manager-session.py` + timer, installed by install-heartbeat.sh.

## Why
- Independent of the watchdog and of GitHub's scheduler; runs whenever the server runs. "Whole server down" stays with the GitHub check, the only place that can see it.
- The lock is the one fact that means "a Claude session runs" (tools/cl takes it; the watchdog reads it).
- One issue per outage: the issue number is kept in a state file, so a later tick, or the GitHub check closing claude-stuck issues, cannot make it post again. The body carries a hidden marker; check-heartbeat leaves marked issues alone (only the server knows when the session is back).
- Not an outage: STOP-ALL and a fresh PAUSE (the watchdog's own 60-min limit). After a reboot the clock starts at boot time, so the watchdog gets its start first.
