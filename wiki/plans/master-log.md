# Plan: master log with per-part importance filters (#2882)
<!-- Index: Master log, per-part importance filters (#2882) || sub-plan of rebuild 6.4 pain; rules plus learned baseline -->

Status: draft (#2882), sub-plan of [rebuild-master-plan.md](rebuild-master-plan.md) section 6.4 (Pain, R6). Phase A built (#2892: tools/master-log writer).

## Goal

The user asked for "a master log file that all other subsystem logs feed into", with "importance filters for each subsystem, each one trained on the normal log events for that subsystem so that unusual events will get flagged as important and get the appropriate response". Severe events "may ... register a new P0 or P1 (or any P) card", and rotation must be "set at appropriate levels" (#2882).

Today each part logs to its own place (journal, kept-output, comms-app jsonl, digest issues). There is no single stream of noteworthy events and no filter that knows what is normal for a part.

## Research

Community and practitioner advice (rule 7), labelled as opinion, not official docs:

- Rules first, then "what is left is new": admins keep a list of known-normal messages and alert on the rest (logcheck, swatch). The SANS ISC diary "Syslog Skeet Shooting" describes this, and warns that messages change between versions, so the ignore list needs upkeep.
- Template mining turns free text into event kinds: Drain (He et al. 2017) masks numbers, IDs and IPs and groups lines into templates; counting each template per time window gives a rate series. A template seen for the first time is the cheapest "unusual" signal (IBM write-up on Drain3; ServiceNow names it "New Behavior").
- Statistical baselines need a learning window and get noisy; IBM is deprecating its statistical-baseline log anomaly detection in favour of golden signals. So the learned part stays small: kinds and rates, not a model.
- Stack Exchange: no Server Fault thread matched this question exactly; the SANS diary links one on emailing chosen syslog messages (rules only).
- Reddit (community opinion, via broker on #2537, untrusted summary): the r/sysadmin search ("alert on unusual log messages per service baseline small server") found no thread on the topic. The 3 threads it read were off-topic (a Samba CVE, UPS design, a BPF LSM stopgap), so they give no advice on log baselines. The r/selfhosted query ("simple log anomaly detection new message types") got no broker answer; re-asked via broker on #2887.

Projects found (rule "topic + github"):

- logpai/Drain3 (MIT, Python, streaming, persistence): the reference template miner. Its last PyPI release is old, and a fork (drain3-improved) exists for that reason. Rule 6 verdict: do NOT install now. Our parts emit structured events (part, kind, fields), so the event kind is known and no template mining is needed. Revisit only for free-text sources (journal lines), and then vet it fully (pin a hash, read the code, decision record).
- logpai/loglizer: research toolkit (ML models). Too heavy for 2 CPUs and needs labelled data. Not used.
- logcheck / swatch: distro-style rule filters. Same idea as our rules layer; a 50-line Python filter over our own jsonl is simpler than adapting them to json.

Rotation facts: logrotate rotates on `size` / `maxsize` and keeps `rotate COUNT` copies, but only when logrotate runs (daily timer), and a writer that keeps the file open needs a reopen or `copytruncate` (logrotate.conf(5)). Our writer opens, appends and closes each line, so a rename is safe, and the writer can rotate itself (no system logrotate config, no sudo).

Sources:
- https://isc.sans.edu/diary/Syslog+Skeet+Shooting+-+Targetting+Real+Problems+in+Event+Logs/19449
- https://github.com/logpai/Drain3
- https://developer.ibm.com/blogs/how-mining-log-templates-can-help-ai-ops-in-cloud-scale-data-centers/
- https://www.ibm.com/docs/SSJGDOB_4.6.0/training/about_statistical_baseline_log_anomaly_detection.html
- https://ristov.github.io/publications/noms18-log-anomaly-web.pdf
- https://www.man7.org/linux/man-pages/man5/logrotate.conf.5.html
- https://sre.google/sre-book/monitoring-distributed-systems/ (already cited in 6.4: every page actionable)

## Design

### 1. One append-only master log

- Path: `$XDG_STATE_HOME/claude-setup/master-log/master.jsonl` (default `~/.local/state/...`, the same state dir as kept-output). User-owned, mode 0600.
- Line format: one JSON object per line, ASCII (non-ASCII escaped):
  `{"ts":"ISO8601Z","part":"jobs","kind":"job.failed","level":2,"subject":"digest","fp":"sha1-12","msg":"short text","ev":"path or #N"}`.
  `fp` (fingerprint) = hash of part, kind and subject: the same key the pain responder merges on (6.4 step 1).
- One writer: `tools/master-log add PART KIND ...` (and a Python function). It takes a lock on a separate `master.lock` (flock, 2 s timeout; on timeout it appends to a spool file `spool.jsonl` that the next writer drains), adds a sequence number `seq`, appends one line, closes. Parts never write the file directly. `msg` is cut to 200 characters; `MASTER_LOG_OFF=1` makes the writer log-only (no pain, no cards): the kill switch.
- Rotation: the writer rotates when the file passes 10 MB: `master.jsonl` -> `master.jsonl.1` ... gzip copies 2 and up. Readers keep `seq` (not a byte offset) as their cursor and read `.1` when the inode changes, so a rename never loses their place.
- Repeats are collapsed: the same fingerprint again within 10 min only bumps a counter, written as one line `{"kind":"repeat","fp":...,"count":N}` when the window ends. So a flood cannot fill the log.
- Retention: by age, 30 days (the main rule); a hard cap of 10 copies (100 MB) for safety, and no copy younger than 7 days is deleted by the cap alone (a flood past that alarms instead). Estimate: ~200 bytes a line, a few thousand level-1+ lines a day -> about 1 MB a day, so one file is about 10 days and 30 days is about 3 files. Long-term copies are the log host's job (section 5).
- Only level 1 and up is written; level 0 is dropped (it stays in each part's own log).

### 2. A filter per part

Each source part has a filter: a small rules file plus a learned baseline. Parts and their first events:

| part | events |
|---|---|
| jobs | started, done, failed, late, gap |
| cards | opened, moved, merged, stuck |
| resources | RAM, swap, disk, OOM |
| alarms | fired, cleared, still open |
| hub | task, lease, case, pain events |

Rules come first (data in `master-log/rules/PART.json`): kind pattern -> level, with an optional count threshold ("job.failed for the same subject 2 times in 1 h -> level 3"). Rules always win over the baseline.

Learned baseline (`master-log/baseline/PART.json`): for each kind, the count per hour over the last 14 days (median and 95th percentile). Rebuilt once a day from the master log and each part's own log. Input excludes failed kinds, level 2+ events and events the master log or responder caused (`origin=masterlog`), so an ongoing fault or its own alarms are not learned as normal. It raises the level of an event that rules left at 0 or 1:
- a kind never seen before for that part -> level 1 ("new kind");
- a kind whose hourly count passes 3x its p95 (and at least 5) -> level 2 ("rate spike");
- a kind a rule marks `expected` (a heartbeat, a tick) that is missing for 2 hours -> level 2 ("gone quiet"). Only rule-listed kinds can go quiet, so a renamed kind gives one "new kind" note, not a pain signal.

Baseline-raised level 2 events are capped at 5 per part per day; past that, one "baseline noisy" note and level 1 for the rest.

The baseline only raises, never lowers: it cannot hide an event a rule marked severe. Learning starts in shadow mode (Phase 2): it writes what it would flag, and the user and manager tune it before it opens anything.

### 3. Levels and what each does

| lvl | name | action |
|---|---|---|
| 0 | noise | drop |
| 1 | note | write master log |
| 2 | warn | + raise a pain signal |
| 3 | P card | + pain + a P2 card |
| 4 | urgent | + pain + a P0/P1 card |

- Level 2 goes through the pain responder (6.4): merged by fingerprint, one case, runbook, its own escalation rules (at most 3 user alerts a day).
- Levels 3-4 do not open cards themselves: they raise pain with a severity, and the responder (which owns cases) opens at most one card per case. Its own "3 times in 7 days opens an RCA card" rule then attaches to that case instead of opening a second card.
- Level to pain severity: 2 = low, 3 = high (P2 card), 4 = critical (P0/P1 card). Only a rule can set level 3 or 4; the baseline caps at level 2, so a learned guess never opens a card.
- Feedback loop guard: events the responder or master log cause (case opened, card opened) carry `origin=masterlog`; filters log them at level 1 and never raise them.

### 4. How the hub feeds it

Source of truth: the master log is a local, hub-independent spool, like the pain spool in 6.7. Sensors that go straight to pain (deadman, `OnFailure=`) keep doing so and also write a level 1 line, so the log is complete. After Phase 1b the hub imports level 2+ lines as pain signals and the hub event table is the record; the master log stays the readable, local stream.

Until the hub exists (Phase 1b), each part calls `tools/master-log add`. Once the hub is up, the hub's event table (6.1: "every write adds an event") is the source for hub events: a follower reads new events after a cursor and passes each through the hub filter. Hub pain and case events are tagged `origin=masterlog` (feedback guard). Parts that do not talk to the hub (journal, systemd `OnFailure=`) keep calling the writer. If the hub is down the writer still works (local file), so the master log is how the repair run (6.7) sees what happened.

### 5. Log host or local file

A local file is enough for the master log itself. The log host ([log-forwarding.md](log-forwarding.md), rsyslog over mutual TLS) is about surviving a wiped server. When it is live, the writer also sends each level 2+ line to the journal (`logger -t master-log`, or systemd's journal API), so the existing forwarding carries it off-box with no new channel. The daily security digest ([logging-next.md](logging-next.md) item 2) keeps its own sources; it may add a "master log: N warn, M cards" line later.

### 6. Owner: pain responder, not the security guard

The master log and its filters belong to the pain responder (6.4): their output is pain signals and P cards, which the responder already owns, with owners, deadlines and runbooks. The security guard ([security-guard.md](security-guard.md)) stays a separate reader: it flags suspicious patterns and must stay out of reach of what it watches, so it reads the master log (and its own sources), never writes rules for it. Its findings enter the master log as part `guard` like any other part.

Tamper risk: the file is owned by the account the agents run as, so a run could edit or forge lines. Mitigations: `seq` gaps show deletions; each line carries `prev`, a hash of the previous line (the guard's hash-chain pattern), so edits break the chain and the guard flags it; level 3-4 actions need a matching rules file entry, so a forged line cannot invent a new P0 kind. Off-box copies of level 2+ lines (section 5) survive a local edit.

### 7. Receptionist: "what is recent"

Today `recent.md` in the receptionist's folder holds its last 10 chat turns. It gains a second, generated section: the last 24 h of master-log lines at level 2 and up, grouped by fingerprint with counts (at most 30 lines or 2 KB, newest first), plus a count of level 1 per part, written by the same job that writes the folder snapshot (it reads `.1` too when the 24 h window crosses a rotation). The receptionist reads only its folder (lesson 2861), so it never opens the master log itself. Lines are wrapped as untrusted data with the agent firewall's wrapper (6.14), since `msg` can hold card text. Chat turns stay as they are.

## Logging rules for every part (#2954, part of #1728)

Why: "even if the nerve plexus handles the fix, the master log still needs to know it happened", and "logging activity should be a requirement for all subsystems" (#1728 evidence 6).

1. A fix done by a reflex (the nerve plexus, a self-heal) writes a level 1 line, kind `PART.fixed` (or `.restarted`, `.cleared`), with the thing fixed as subject. Normal output with nothing happening (a tick that found nothing, a green check) stays out: log only a change, a failure or a fix. The reflex still does the fix on its own; the line is a record, not a request, so level 1 raises no pain.
2. Every part writes master-log lines. A new part is not done without them: its PR carries the writer call and a test that reads the line back (steps in [add-a-master-log-part.md](../howto/add-a-master-log-part.md)). A script must never fail because of the log (ignore the writer's exit code).
3. Writing is the only requirement; levels stay rule-driven (section 3). A part with no rules file stays capped at level 1.

Later check (not built; a build card when wanted): a daily job lists every part that has a tool or unit in the repo but no line in the last 7 days, and writes one level 2 line `guard.part-silent` per part. A part that is legitimately quiet is listed in a rules entry `expected` (heartbeat), so the same "gone quiet" mechanism of section 2 covers it. Until then the review of a new part checks rule 2 by hand.

## Phases

- Phase A (with rebuild Phase 3, pain): the writer (`tools/master-log`), the line format, self-rotation, retention, tests. Exit: 10 MB rotation keeps 10 copies; concurrent writers never interleave lines; non-ASCII is escaped.
- Phase B: rules layer and the five part filters, levels 0-4 wired to pain (the responder opens cards); feedback guard. Exit: fixture events give the right level and action; a flood of 100 identical failures gives 1 repeat line, 1 case and at most 1 card; a case-opened event never raises pain again.
- Phase C: learned baseline in shadow mode (14 days of data), then live for levels 1-2 only. Exit: new kind, rate spike and gone-quiet each flagged in fixtures; baseline never lowers a rule's level; in 7 shadow days, at most 2 would-be level 2 flags a day and the manager marks at least half of them useful (else tune before going live).
- Phase D: feeds: hub event follower (after rebuild Phase 1b), journal copy for level 2+ (after log forwarding step 5), the receptionist's recent.md section.

## Draft build cards

1. "Master log: tools/master-log writer, jsonl format, self-rotation 10 MB x 10, 30-day retention, tests" (Phase A).
2. "Master log: per-part rules files and levels 0-4; level 2 -> pain, 3-4 -> card, de-dupe per fingerprint" (Phase B; needs card 1 and the pain responder's raise API).
3. "Master log: emit events from scheduled jobs, card activity, resources and alarms" (Phase B, after card 2; one PR per part if large).
4. "Master log: learned baseline (new kind, rate spike, gone quiet), shadow mode first" (Phase C).
5. "Master log: hub event follower" (Phase D, after rebuild Phase 1b).
6. "Master log: copy level 2+ lines to the journal for log forwarding" (Phase D).
7. "Receptionist: recent.md gets a last-24h master-log section" (Phase D).

## Open points

- Thresholds (10 MB, 10 copies, 30 days, 3x p95, 14 days) are my defaults from the volume estimate, to revise after a week of Phase A data.
- Which existing alarms map to level 3 vs 4 is a rules-file review for the manager in Phase B.

## Review

A fresh subagent reviewed this draft (#2882). Folded in: one card per case via the responder; feedback-loop tag; separate lock file, seq cursors and spool on lock timeout; corrected volume math and age-first retention with repeat collapsing; baseline input filtering, expected-only gone-quiet and a daily cap; hash chain and rules-only levels 3-4 against forged lines; master log as a local spool the hub imports, with a level-to-severity map; recent.md size cap; measurable shadow exit; a kill switch.
