# alarm-agent (#1180)

L2 (a Sonnet with no tools) triages watchdog alarms into worker cards.
Plan: [alarm-agent](../../../wiki/plans/alarm-agent.md), Design 4-8 (card B).

**State: dry run.** the clock job `modules/clock/user-jobs.d/alarm-agent` sets `ALARM_AGENT_FILE=0`: the
agent asks L2 and logs what it WOULD do; it files nothing, reruns
nothing, sends nothing. Turn filing on (`=1`) only after card C merges.

## Parts

- `run-alarm-agent.py`: the agent itself (gates, dedup, L2 triage, card filing).
- clock job `alarm-agent` (modules/clock/user-jobs.d): runs it every clock tick (15 min, was 10, #2599) under flock; sets `ALARM_AGENT_FILE=0` (dry run).
- `tests/`: `test_run_alarm_agent.sh`, with fakes for everything outside.

## First run

    D=modules/claude/alarm-agent
    python3 -I $D/run-alarm-agent.py
    tail alarm-agent/agent.log

The log is in STATE_DIR.

It reads `alarm-inbox.jsonl` (the watchdog writes it at streak 6).
Events in `agent.log`: held, skipped, would_file, would_rerun, l4,
and (filing on) filed, comment, rerun.

## Install / Check / Undo

It runs as a clock user job (#2599): no unit to install. The
clock picks the job up from modules/clock/user-jobs.d.

Check: `tail alarm-agent/agent.log`. Undo: delete the job file.
Dry run (`ALARM_AGENT_FILE=0`) is set in the job.

## What it does

1. Gates: STOP-ALL, usage pace not `ok`, `usage-pause-until`, or any
   non-allowlisted (L4-only) key in `watchdog.json`: log "held", keep
   the inbox, retry next run.
2. Dedup: a key handled in 24 h is skipped; a key with an open card
   gets a comment.
3. Self-reference (the stuck card has label `alarm`) or the cap of 3
   new cards a day: an L4 item (`secretary add-local alert`).
4. STUCK PR whose failing job `tools/find-ci-flake` calls a flake: one
   `gh run rerun --failed` per PR per head, no card.
5. Else L2 (`run_model` of `triage-issue-with-l1`). It gets the key,
   runbook row, top 5 wiki matches (lessons, decisions, howto), the
   last 10 corrections, route log tail and failing checks, scrubbed.
   Output `{cause, title, plan, files}` is capped and scanned; a
   secret, URL, protected path, sudo, gsu or deploy goes to L4.
6. Card: Queued, labels `worker-ok alarm P1`, fixed "Plan:" body that
   tells L3 to check every finding and end with `L2 check: right` or
   `L2 check: wrong: WHY`; L2's text is a separate "[L2 dispatch]
   Brief:" comment wrapped as data.

## Test

    D=modules/claude/alarm-agent/tests
    bash $D/test_run_alarm_agent.sh

All fakes (gh, board, secretary, model, pace, flake); no real cards.

## Not here yet (card C)

Outcome check, daily digest, `board send-back`, writing
`corrections.jsonl`.

Pacing (decision 0247): a job others wait on (planner, routing, review, replies) runs from the 1-min lane or on an event, never on the slow clock lane.
