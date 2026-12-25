# Plan: rebuild Phase 3 (pain: signals, cases, responder) (#1749)
<!-- Index: Rebuild Phase 3 sub-plan || draft, pain signals, cases, responder, runbooks; part of #1728 -->
Topics: board-and-github testing

Status: accepted on #1728 (by 2026-12-21, the date of its exit report). Built: pain responder, pain sensor producers, exit report ../reports/rebuild-phase-3.md (#1789, #1994, #2009, #2016). Partly: no live sensor is proven on the real host; container run in a worker account (#1926). Waiting on: nothing.

Sub-plan for Phase 3 of wiki/plans/rebuild-master-plan.md (plain text: that plan is not on main yet, PR 1547). It follows that plan's sections 4 (RCA map), 6.4 (Pain), 7 (flows B, D, E), 9 and 16. Part of #1728. Phase 1a (contract, stub, harness skeleton, see wiki/plans/rebuild-phase-1.md) must be done first. Phase 1b (real hub), Phase 2 (clock) and Phase 4 (runner) run beside this phase, so Phase 3 codes against the stub and stand-ins.

## Scope and exit (from the master plan)

Phase 3, pain. Exit:

- E1: each RCA scenario written so far (0001-0032, 32 pages on main) opens one case with the right owner and runbook.
- E2: a flood of 100 signals opens 1 case.
- E3: the 3-a-day cap holds.

Also in scope, from 6.4: merge repeats by fingerprint, a case has an owner and a deadline, run the runbook then check the sensor clears, then a `claude -p` diagnosis run (30 min deadline), then tell the user (cap 3 a day), and the same fingerprint 3 times in 7 days opens an RCA card. Grouping and inhibition were left to this sub-plan "if the counts show a need" (decided below).

Out of scope: the sensors that live inside other parts (the clock's late-start and lease sensors are Phase 2; hook deny counters and run heartbeats are Phase 4). Phase 3 builds the receiver and the `pain raise` tool they call, plus the resource and flow sensors (6.4) that belong to no other phase.

## Design

### What it reuses from today

- The hub contract routes `POST /pain`, `GET /cases`, `POST /cases/{id}/close` (Phase 1 plan). Phase 3 adds fields by a PR to the contract file and stub first (Phase 1 rule), never to the hub alone.
- Existing user channel: `tools/secretary say` (reply and report path). The responder talks to the user only through a `notify_user(text)` function whose default is that tool. It never pushes a phone alert: R23 allows push for deadline events only (6.3, decision 0150).
- The runbook scripts reuse today's tools instead of new logic: restart helpers, `tools/route-cards-to-workers` re-run, the claim gate, `tools/deadline`. Nothing old is edited, so the live system is not at risk. Read each before wrapping it.
- RCA pages in wiki/rca/ are the source for the case table below.

### Data

A pain signal (hub object): `source`, `kind`, `severity` (1-3), `subject` (a card, PR, unit or file), `evidence` (text, max 2000 chars, marked as data), `fingerprint`, `ts`. Fingerprint = sha256 of `source|kind|subject` with digits and hashes in the subject stripped, so "PR 1057 head abc" and "PR 1057 head def" merge. The emitter may pass its own fingerprint.

A case (hub object): `id`, `fingerprint`, `kind`, `owner` (a role), `runbook` (a name), `state`, `deadline`, `signal_count`, `subjects`, `first_ts`, `last_ts`, `attempts`, `escalated_at`, `parent` (for a storm, below).

States, each a hub write that adds one event: `open` -> `runbook` -> `verifying` -> `closed` (sensor cleared) or `diagnosing` -> `escalated` -> `closed`. Every state is stored, so a responder that dies resumes from the case, not from memory.

Contract additions, all in step 1's contract PR (the Phase 1 contract lists only `/pain`, `/cases` and `/cases/{id}/close`): `POST /cases/{id}/claim`, `agent.cursor` (get and set), events `user.notified` and `user.notify_held`, a case `subjects` list, and the stub firing a hub deadline from `HUB_CLOCK_FILE` for `settle_s`. Rule, tested on the stub and the hub: at most one non-closed case per fingerprint, enforced by the store (a unique index), not by the responder. Two responders, or a retry, cannot open two cases.

The catalog, `modules/pain/catalog.json`, is the one place that says what each `kind` means: `owner`, `runbook`, `sensor` (a read-only check that exits 0 when healthy), `settle_s` (wait before re-checking), `deadline_min`, `severity`. The responder holds no kind-specific code. A kind not in the catalog opens a case with owner `manager` and runbook `diagnose-only`, plus a signal that the catalog needs a row (never dropped silently).

Counters for the cap live in the hub as events (`user.notified`), not in a local file, so a restart cannot reset the count.

### The case table (E1)

Each RCA becomes one kind with an owner and a runbook, written to the catalog in step 1. Generic runbooks (8 scripts, parameterised in the catalog): `retry-task` (put the task back with the error in the brief), `restart-unit` (restart a user unit, no sudo), `resync-from-hub` (rewrite a projection from hub truth), `requeue-review` (new reviewer task for the head sha), `freeze-merges` (stop the merger, open a revert task), `restore-handoff` (rebuild a handoff from the journal), `slow-down` (lower slots and wait for the limiter reset), `diagnose-only` (go straight to the diagnosis run). My first mapping, to be checked against each RCA page in step 1 (the step may change a row and says so in its PR):

- 0001 `cursor_stuck`, owner ingest, restart-unit.
- 0002 `ci_failing` (an empty CA path found by the new e2e job), owner tests, diagnose-only. 0015 `data_wiped`, owner log-role, diagnose-only.
- 0003 `duplicate_post`, owner relay, diagnose-only.
- 0004, 0008, 0012 `ci_failing`, owner tests, diagnose-only.
- 0005 `unchecked_push` (ship pushed a tree it never checked), owner merger, diagnose-only.
- 0006, 0007, 0014, 0022, 0024 `state_mismatch`, owner sync, resync-from-hub.
- 0009 `handoff_missing`, owner runner, restore-handoff.
- 0010 `store_locked`, owner hub-owner, restart-unit.
- 0011, 0013, 0016, 0017 `bad_post`; 0026 `guard_refused` (a reply refused by the ask guard), owner ingest, diagnose-only. The `bad_post` kind: owner ingest, diagnose-only (the post is already out; the diagnosis run decides on a retraction).
- 0018, 0020 `tool_crash`, owner dispatcher, restart-unit.
- 0019 `main_red`, owner merger, freeze-merges.
- 0021 `idle_with_work` (caps left workers idle with cards queued), owner limiter, diagnose-only. Slowing down would be the opposite fix.
- 0023 `verdict_invalid`, owner reviewer, requeue-review. 0030 `verdict_stale` (head moved), owner merger, requeue-review.
- 0025 `unread_attachment`, owner ingest, retry-task.
- `hook_deny_repeat` (no RCA yet; repeated hook denials, no producer yet), owner runner, retry-task.
- `tool_failure_repeat` (no RCA yet; modules/hooks/failure-counter.py raises it on a 2nd identical tool failure, decision 0216), owner runner, retry-task.
- 0027 `stuck_pr`, owner merger, requeue-review.
- 0028 `unsaved_work`, owner runner, restore-handoff.
- 0029, 0032 `past_due`, owner = the task's role (merger or reviewer), diagnose-only: their causes (no browser on the worker, fix runs past the attempt limit) repeat under a requeue. Only `past_due` with attempts under the limit may use requeue-review.
- 0031 `resource_oom`, owner limiter, slow-down (a loop that ate RAM: fewer slots does help).

That is 22 kinds for 32 RCAs. Step 1 adds a column "does the runbook fix the cause? y/n" and sends every "n" to `diagnose-only`.

E1 limit, stated plainly in the exit report: the scenarios inject the signal a sensor would emit (quoting each RCA's symptom), so E1 proves the catalog, the case, the owner and the runbook, not that today's sensors emit that kind. Each sensor is its owning phase's exit test. Each scenario runs on a fresh stub with a reset clock and its own fake day, so scenarios never merge into each other or share the daily cap. A new RCA page adds a catalog row (a test in step 6 fails when an RCA page has no row, so the table cannot rot).

### Responder (plain code, not an LLM)

`modules/pain/responder.py`, stdlib Python, a client of the hub. It follows `GET /events?after=N&wait=S` (the long-poll watch), so it needs no timer of its own. On a `pain.raised` event:

1. Look up the fingerprint. An open case: add 1 to `signal_count`, update `last_ts`, stop (this is the merge).
2. Else open a case from the catalog (owner, runbook, deadline = now + `deadline_min`). Storm rule below first.
3. Run the runbook (state `runbook`): a script from `modules/pain/runbooks/`, run with `timeout 300`, no sudo, only tools on a flat allow-list file (the same flat-file idea Phase 2 uses for the repair role until the Phase 4 dispatcher). Output is stored as case evidence, as data.
4. Wait `settle_s` on the hub clock (a hub deadline, not a sleep), then run the catalog sensor (state `verifying`). Exit 0: close the case, write the event. Else go to 5.
5. Diagnosis (state `diagnosing`): one `claude -p` run, 30 min hard stop, briefed with the case, evidence and runbook output marked as data. Until the Phase 4 runner exists it is `timeout 1800 claude -p ...` behind one function `start_diagnosis(case)`; Phase 4 swaps the function body, nothing else. Dying or timing out counts as "no fix".
6. Sensor still failing after diagnosis, or the case past its deadline: escalate (state `escalated`): `notify_user`, subject to the cap.
7. A fingerprint with 3 cases in 7 days (counted from cases; merged signals inside one case do not count): open one RCA card request through the old board path (fake gh in tests), once per fingerprint per 7 days.

Heartbeat: the responder posts a heartbeat each minute. The clock (Phase 2) reads it each tick and hands a stale one to the watchdog; a responder cannot handle its own case (6.4). Until Phase 2 exists, the scenario advances the fake clock and checks the stale heartbeat itself.

If the hub is down: the responder gets connection errors, backs off (1, 2, 4... up to 60 s) and keeps no state of its own. Signals emitted meanwhile are the emitter's job (Phase 4 outbox); the `pain raise` tool retries with an idempotency key (contract rule 2) for 2 min, then writes the signal to a spool file that the responder drains when the hub is back. A spooled signal older than 24 h is dropped with a log line, and replays carry the same idempotency key, so a long outage cannot double-open a case. The repair run (6.7, Phase 2) covers a hub that stays down.

### Flood and grouping (E2): decided now

Counts needed? 6.4 said "if the counts show a need"; this plan decides now, by design, not by data (a deviation the manager confirms on #1728; the literal exit "100 signals open 1 case" needs grouping): a hub outage makes every part raise at once, and Alertmanager's own docs describe grouping and inhibition for exactly this. Three rules, all small:

- Same fingerprint: merge (responder step 1). 100 identical signals give 1 case, `signal_count` 100.
- Same group: for a kind the catalog marks `groupable`, while a case is open, a signal with a new fingerprint, the same `kind`, the same owner, and the same source family (the part of `source` before the first dot) joins that case: its subject goes into the case's subject list and `signal_count` rises. So 100 signals about 100 different subjects of one kind also give 1 case (the literal exit). The owner then sees one case with a list, not 100 cards. Cost: two unrelated PRs stuck at once share a case; the runbook runs per listed subject.
- Storm: when one source family has opened more than 5 cases in 10 min (many kinds at once, as in a hub outage), the next signals from it attach to one parent case of kind `storm` (owner manager, runbook `diagnose-only`). Escalating its children is suppressed while the parent is open; the user hears about the parent only. The threshold is one number in the catalog header; the manager may change it on #1728.
- Inhibition: an open case of kind `hub_down` (raised by the deadman path, Phase 2) mutes escalation (not case opening) of every other case until it closes. Cases still open and are checked afterwards, so nothing is lost; only the user messages wait.

### The cap (E3)

`notify_user` is the only way to message the user for pain, and it goes through one gate in `modules/pain/notify_gate.py`: count `user.notified` events since local midnight (time zone from config, not hard-coded) on the hub clock; if the count is 3 or more, do not send, write `user.notify_held` with the case id instead. The next day's first gate pass sends one digest message first (it takes 1 of that day's 3, before any new case), listing held cases oldest first, one line each; new escalations then use the remaining 2. A day with held cases never sends a 4th message. A case that is still open at 2x deadline is not exempt: the cap holds for everything, the same default as the master plan (my default, user may change). Why one gate: a test that shows the cap for one path would not show it for another.

### Failure handling

- Responder crash: state is in the hub; on start it replays `GET /events` from its stored cursor (kept in the hub as `agent.cursor`) and finishes cases in `runbook` or `verifying`. A runbook that ran twice must be safe: every runbook is idempotent (tested by running each twice).
- Two responders: the unique index and claims on cases (`POST /cases/{id}/claim`, same lease as tasks) give one winner.
- A runbook hangs or fails: `timeout`, the output is stored, the case goes on to the sensor check (a failed runbook is not an escalation by itself).
- Runbook outside the allow-list: refused, case goes to diagnosis, a signal `runbook_denied`.
- Evidence with instructions in it (a GitHub comment can reach it): always passed to the diagnosis run in a data block; the run's tool allow-list is the same flat file; no sudo.
- A bad signal: rejected with 400 and the field (contract rule 6), never stored.
- Self-pain: the responder raising on its own failure loops. Rule: signals with `source` `pain.responder` never open a case from inside the responder; they go to a separate file the clock (Phase 2) reads each tick and hands to the watchdog, not to the spool the responder drains. A test checks that a failing responder opens no case about itself.

### How each exit test runs on the harness

The harness is Phase 1a's skeleton: podman, a fake clock (`HUB_CLOCK_FILE`), fake gh (logs every call, a write not in the scenario fails it), fake claude (a script of steps, exit codes, 143 on timeout), on the stub (later the hub: same file, `--target`). Phase 3 adds a fake `secretary` that logs `say` calls.

- E1: `tests/pain/test_rca_cases.py` reads the catalog and `wiki/rca/*.md`, and for each RCA runs scenario `tests/harness/scenarios/pain-NNNN/` (generated from one table, `tests/pain/rca-signals.json`: the signal the sensor would emit, plus the expected kind, owner, runbook). Each scenario: inject the signal, advance the clock past the deadline, expect exactly 1 case with that owner and runbook, the runbook run once, and (fake sensor still failing) one diagnosis run and one user message. Also each RCA's wrong-owner check: the expected owner is spelled out in the test, not read back from the catalog, so a catalog edit shows up as a red test.
- E2: `test_flood.py`: the three shapes above; each ends with 1 runbook run per case and no more than 1 user message.
- E3: `test_cap.py`: 5 cases escalate in one fake day -> 3 `say` calls, 2 `notify_held`; advance past midnight -> 1 digest. Also with a restart of the responder in between (the count survives).
- Resilience: kill -9 the responder mid-runbook, restart, expect one case, one finished runbook (idempotent), no second user message.

## Phases

One PR each, one worker, in order (steps 1-7 build; step 8 closes). Size target: under about 400 changed lines per PR (wiki/worker-notes.md); a step that goes over splits its tests into a second PR.

1. Catalog, signal model and contract additions. Title "#NNN Pain catalog and case table". Files: `modules/pain/catalog.json`, `modules/pain/README.md`, `tests/pain/rca-signals.json`, `tests/pain/test_catalog.py`, contract additions (pain fields, case fields, unique open fingerprint) and the matching stub change. Done when: every wiki/rca page has a catalog row (test fails on a missing one), every runbook name exists as a script, the contract tests pass on the stub with the new fields, and a mutation (drop a row, rename a runbook) is caught. Day 1. Open question: the rows above are a first mapping; this step corrects them against the RCA pages.
2. `pain raise` and fingerprint. Title "#NNN pain raise tool and fingerprint merge". Files: `tools/pain-raise`, `modules/pain/fingerprint.py`, `modules/pain/spool.py`, `tests/pain/test_fingerprint.py`, `tests/pain/test_raise.py`. Done when: digits and hashes merge, a repeat with an idempotency key stores once, the spool drains when the stub returns, and a mutation (fingerprint includes digits) fails the merge test. Day 1.
3. Responder core. Title "#NNN Pain responder: cases, merge, resume". Files: `modules/pain/responder.py`, `tests/pain/test_responder.py`. Done when: a signal opens one case with the catalog owner and deadline, a repeat merges, two responders open one case, kill -9 and restart in state `runbook` (with a fake runbook) resumes without a second case, a stale responder heartbeat is seen by the scenario; a mutation (skip the open-case lookup) fails. Day 2.
4. Runbooks and sensor re-check. Title "#NNN Pain runbooks and verify step". Files: `modules/pain/runbooks/` (the 8 scripts), `modules/pain/allowlist.txt`, `modules/pain/verify.py`, `tests/pain/test_runbooks.py`. Done when: each script runs twice with the same result, a script outside the allow-list is refused, a sensor that clears closes the case, one that does not moves it to diagnosing, kill -9 mid-runbook finishes once; `restore-handoff` works from a journal fixture (Phase 4's journal is not built; the fixture is the contract's journal entry type `handoff`); mutation (ignore the sensor result) fails. Day 3.
5. Diagnosis, escalation and cap. Title "#NNN Pain escalation: diagnosis and 3-a-day cap". Files: `modules/pain/diagnose.py`, `modules/pain/notify_gate.py`, `tests/pain/test_cap.py`. Done when: E3 passes on fake time (3 sent, rest held, one digest first next day, never a 4th, count survives a restart), diagnosis stops at 30 min on the fake clock; mutation (cap 4) fails. Day 3-4.
6. Flood, storm, RCA card. Title "#NNN Pain flood: grouping, storm, RCA card". Files: `modules/pain/storm.py`, `modules/pain/rca_card.py`, `tests/pain/test_flood.py`, `tests/pain/test_rca_card.py`. Done when: E2's three shapes pass, inhibition (tested with an injected `hub_down` signal; the Phase 2 end-to-end check waits for the join days) mutes escalation only, 3 cases for one fingerprint in 7 days make one RCA card request. The RCA card runs in dry-run (writes the request to the hub, no gh call) until Phase 5; a flag turns it on. Mutations (storm threshold off by one, grouping ignores owner) fail. Day 4.
7. The 32 RCA scenarios. Title "#NNN Pain scenarios for every RCA". Files: `tests/harness/scenarios/pain-*` (generated), `tests/pain/test_rca_cases.py`, an opt-in entry (`PAIN_E2E=1`) in `tools/local-tests.d`; on by default only after two clean weeks, and the 32 run as one container with a 10 min cap, not 32 containers. Done when: all 32 pass in podman on the stub, a deliberately wrong owner in the catalog fails exactly that RCA's scenario, and when Phase 1b's hub is merged the same scenarios pass with `--target hub`. Day 5.
8. Exit report, how-to and unit draft. Title "#NNN Pain: exit report and unit draft". Files: `modules/pain/pain-responder.service.draft` (checked with `systemd-analyze verify`; installing it is a gsu approval and a manager step, not part of these PRs), `wiki/howto/raise-pain.md`, exit report on #1728 with each exit test's output and the E1 limit. Done when: E1-E3 each have a pasted passing run. Day 5, plus one buffer day (six days: the phase's five days plus one).

The shared signal schema (the `pain raise` fields) is owned by step 1 here; Phase 4's stand-in receiver uses it unchanged, and any change goes by a contract PR.

If it slips, step 8's how-to and the RCA card move to the join days. Steps 1 and 2 touch no hub code and can start the day Phase 1a ends; step 1 depends on the hub owner (Phase 1b) accepting contract additions, and the stub carries them meanwhile.

## Risks and open questions

- Spike report: wiki/reports/rebuild-spike-1728.md is not on main. Assumed about `claude -p` (to check on arrival, then update step 5 and fake claude): it exits non-zero on error and 143 on a `timeout` SIGTERM; it can read a brief from stdin; hooks may not all fire under `-p`; no run cap flag is reliable, so the 30 min hard stop is `timeout`.
- Section 16 checks this plan depends on: the `claude -p` run cap (diagnosis uses `timeout` only); which hooks fire under `-p` (the `hook_deny_repeat` sensor is Phase 4's, this plan only builds the receiver for it); `OnFailure=` details for oneshot timers (Phase 2; here the `OnFailure=` helper is a script that calls `pain raise`, tested without systemd). Not depended on: the root-unit login check (the responder runs as a normal user, no sudo).
- The mapping of 32 RCAs to 22 kinds is my judgement from the titles in the RCA map; step 1 verifies it against each page. Wrong owner is the likeliest error, and the test names owners explicitly.
- Case counts per RCA are not measured on the live system (no live data in this phase). The storm threshold of 5 in 10 min is a guess; the manager may change it on #1728. Real counts come from Phase 5's shadow run.
- Dependency on contract churn: the unique-open-fingerprint rule and the case claim route need the hub owner (Phase 1b) to accept a contract PR in step 1. If Phase 1b is late, the stub carries them and the E1-E3 tests still pass; the hub tests wait.
- Notification channel: `tools/secretary say` is the old path; in Phase 4/5 ingest takes over. `notify_user` is one function so only one place changes.
- Live-system risk is low: nothing old is edited, nothing installed, no service started. The one CI touch is step 7's `tools/local-tests.d` entry; it is opt-in and capped at 10 min. The RCA card path is dry-run until Phase 5, so no test or wiring bug can open a real card.
- Open question for the manager: is the daily cap per user (3 in total, the master's wording) or per case? This plan uses total. Also open: should the escalation message carry a link to the case in the app? Not designed here (UI: needs wiki/ux-principles.md first).
- Self-escalation by a diagnosis run (it fixes the cause, then the sensor clears): the case closes on the next sensor pass, which is the intended path.

## Sources

Official docs:

- Prometheus Alertmanager (grouping, inhibition): https://prometheus.io/docs/alerting/latest/alertmanager/
- Google SRE, monitoring ("every page should be actionable"): https://sre.google/sre-book/monitoring-distributed-systems/
- Claude Code headless mode: https://code.claude.com/docs/en/headless
- SQLite partial unique indexes: https://www.sqlite.org/partialindex.html
- Kubernetes leases (case claim): https://kubernetes.io/docs/concepts/architecture/leases/
- systemd.service (`OnFailure=` is in systemd.unit): https://www.freedesktop.org/software/systemd/man/latest/systemd.unit.html
- systemd-analyze verify: https://www.freedesktop.org/software/systemd/man/latest/systemd-analyze.html
- Podman run: https://docs.podman.io/en/latest/markdown/podman-run.1.html

Repo: wiki/plans/rebuild-master-plan.md (PR 1547), wiki/plans/rebuild-phase-1.md, wiki/rca/ (0001-0032).
