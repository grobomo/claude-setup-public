# Alarm severity and one line format: plan (#3986)
<!-- Index: Alarm severity and one line format: plan (#3986, part of #1728) || levels per alarm name, line format, PR list -->
Topics: board-and-github wiki-and-docs

Decision: [0274](../decisions/0274-alarm-severity.md). Plan only, no code. Closes the open review point at the end of [master-log](master-log.md) ("which existing alarms map to level 3 vs 4").

## Request

The user asked (chat, 2026-12-28): is there severity for alarms, one format, better management, and how does pain link to alarms.

## Community advice (opinion, not official docs)

Reddit (r/sysadmin, r/devops, via the router; community opinion, weak match: no thread was about severity levels). What fits: (1) add a triage tier and write down repeat issues so they move down to a lower tier (r/sysadmin, about 4 comments), which is the point of a first step in the line format; (2) a cooldown keyed only on the event name can hide a second, unrelated outage, so key repeat-suppression on name plus cause (r/devops, 3 comments); (3) count-based alerts miss slow degradation (r/devops, 1 author). No change to the levels: nothing there argues for more or fewer than 4. Web search found vendor docs, no sysadmin thread, no GitHub project for alarm severity:
- Severity sets the order of response; an open low alarm can matter more than a closed high one (Geo SCADA docs): https://tprojects.schneider-electric.com/GeoSCADAHelp/Geo%20SCADA%202020/Content/AlarmsGuide/AlarmSeverity.htm
- Too many high-priority alarms means tune the levels (Hanwha): https://support.hanwhavision.com/hc/en-001/articles/52310620160019
- Common scheme is 4-5 levels, plus a separate "cleared" state (ITU-T X.733 in ONOS): https://api.onosproject.org/2.5.3/apidocs/org/onosproject/alarm/Alarm.SeverityLevel.html
- Dynatrace uses numbers, 1 most critical to 5 info: https://docs.dynatrace.com/latest/operate/standardized-event-severity.md
- Grafana thread: two levels (warning, critical) may be enough: grafana/grafana issue 6007 (on github.com)

Take-away: 4 levels plus "cleared" is normal. We already have pain levels 1-4, so use them (no second scale).

## Pain levels (existing, master-log plan)

- 1 = log only, no pain (also "cleared").
- 2 = low: pain signal, no card.
- 3 = high: P2 card.
- 4 = critical: P0/P1 card. Only a rule can set 3-4.

## Inventory: where alarms come from

- worker-alarm (`tools/worker-alarm show`): lines named in the runbook. Shown in the app and the watchdog.
- watchdog (office-watchdog check-office): `worker:...` (one per worker-alarm line), `watchdog:alarm`, `deploy:MSG`, `remote:HOST:down`.
- flow line (`tools/flow-line alarms`): own alarms in flow-alarms.jsonl.
- gh limit (`tools/alert-gh-limit`): "gh limit: REST core ...".
- deploy and merge: `deploy:*`, "deploy-main: merge lock busy", MERGE STALLED, OLD PR.
- VPS peers: alarm.peer_silent, hardware failure, Claude auth failure (cross-host-recovery plan, two alert classes).
- master log part "alarms": alarm.fired, alarm.cleared, alarm.open, alarm.peer_silent, failover.*.

Line formats today differ: free text from worker-alarm, key+msg in the alarm inbox (`alarm-inbox.jsonl`), jsonl in flow-alarms, kind+level in the master log. Step 1 of the PR list builds the one-line view over them without changing the sources.

## Level per alarm name

- 4: hardware or provider failure after peer recovery failed; Claude auth failure (NOT LOGGED IN). Above LOW-SUPPLY.
- 3: ROUTER DEAD, ROUTER OFF, ALL IDLE / NO CARDS, START FAILS, STUCK PR, EXAM FAILED, MERGE STALLED, deploy:*, deploy-main merge lock busy, remote:HOST:down, failover.promoted, failover.fenced.
- 2: ROUTER ERRORS, PR CAP, CRASHED, HOST-BUSY, LONG / HUNG, OLD PR, LOW-SUPPLY, SLOW-DISPATCH, no-card-stop, gh limit, watchdog:alarm, alarm.peer_silent.
- 1: alarm.cleared.
- Repeat rule (exists): a level 2 name that fires 2 times in 24 h counts as 3 (alarms.json thresholds). Kept.

Board priority: level 4 = P0/P1, level 3 = P2, level 2 = pain signal only. Levels 3-4 are rules-file entries only, so a forged line cannot invent one.

## One line format

    SEV NAME owner: first step

Example: `3 ROUTER DEAD manager: check timer`. SEV is the pain level, NAME and owner come from the runbook, first step is its first action (one short phrase). Same words in the file, code and docs (#3950). Max 120 chars.

## PR list (one PR per part)

1. Rules: per-name rules in `modules/pain/master-log-rules/alarms.json`, plus its test (`tests/` for master_log_rules). Mark the master-log review point closed.
2. Format: a small `tools/alarm-line` that turns each source line into the one format (reads worker-alarm output, inbox, flow-alarms). New file plus tests.
3. App page: list of open alarms by severity, newest first. Touches `modules/comms-app/` (new page, route, test; run `tools/check-comms-app-browser`).
4. Runbook: `wiki/howto/alarm-runbook.md` gets a level on each line and a plain-words "pain link" section: an alarm at level 2+ becomes a pain signal; 3-4 open a card.
5. Watchdog: `modules/claude/office-watchdog/check-office.py` prints the new format and orders by level.

Each is independent after 1. Open point: the exact sort of equal levels (oldest first proposed).
