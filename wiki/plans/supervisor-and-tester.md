# Plan: supervisor and tester roles (#3869, part of #1728)
<!-- Index: Supervisor and tester roles: triggers, hub kinds, audit, failures, cards 2-8 (#3869) || proposed -->

Status: proposed 2026-12-28 (#3869, planner draft dl-120e41a6). Decision: 0266.

Card #3869 is the plan only. It builds nothing; cards 2 to 8 below build it, one PR each.

## Why

The manager reads every PR and watches every worker. Two jobs are done by one role and by hand: "is the system stuck?" and "does the merged change really work?". Both are slow when the manager is away. Two small roles split them off:
- Supervisor: watches, never changes code.
- Tester: re-checks a merged card against its own "Done when" line, never writes the fix.

Neither role merges, labels, approves or touches secrets. Both write only hub events and card comments, so a bad run cannot do harm.

## Roles

Columns: Role, Reads, Writes.

- supervisor: reads ticks, hub, alarms, PRs; writes alert events
- tester: reads merged PR, card, repo; writes verdict event, note

Supervisor: one run per trigger (below). It lists what is stuck, says who must act, and posts one alert per cause. It does not restart anything.

Tester: one run per merged card with a "Done when" or "Live check" section. It runs the checks in a throwaway copy on a free high port, and posts `met` or `missed`. It never edits the repo. A `missed` makes one P0 candidate for the planner, not for the manager (decision 0233).

Both run on the cheapest model that can do it (global "Subagent models": Haiku for reading logs, Sonnet for the tester's judgement).

## Triggers

Columns: Role, Trigger.

- supervisor: trigger every 15 min (clock tick)
- supervisor: trigger any alarm line due
- tester: trigger PR merged on a worker card
- tester: trigger deploy-main finished

- The supervisor tick is a plain timer that starts a short run only if the cheap pre-check (a script, no model) finds something. An idle system costs no tokens.
- One run per trigger key (role, card or cause). A second trigger for the same key within 30 min is dropped, so a storm makes one run.
- The tester waits for deploy-main, so it checks the live state, not a PR that is merged but not yet deployed.

## Hub message kinds

The hub contract (`modules/hub/contract/hub-api.json`) is additive only: new kinds are new optional events, never a breaking change.

Columns: Kind, Sent by.

- supervisor.alert: sent by supervisor
- supervisor.clear: sent by supervisor
- tester.start: sent by tester
- tester.verdict: sent by tester
- role.skipped: sent by pre-check

Fields:
- `supervisor.alert`: cause, subject (worker or card), since, who_must_act, evidence.
- `supervisor.clear`: the alert id and why it ended.
- `tester.verdict`: card, pr, result (`met` `missed` `unclear`), checks run, kept-output path.
- `role.skipped`: role, key, reason (dropped as duplicate, cap reached).
- `supervisor.clear` doubles as the heartbeat: the pre-check sends one each tick, with no model run, so a healthy idle supervisor is never silent.

## Audit fields

Every role run writes one line to an append-only local log (own hash chain, as in decision 0264), so tampering shows:

Columns: Field, Meaning.

- at: meaning UTC time
- role: meaning supervisor or tester
- key: meaning trigger key
- trigger: meaning what started it
- model: meaning model id
- tokens: meaning input + output
- reads: meaning files and URLs read
- writes: meaning events and comments posted
- result: meaning verdict or alert id
- prev, h: meaning chain link and hash

Test: the verifier lists any line whose `writes` holds something outside the allowed kinds above. That is the check that a role stayed in its lane.

## Failure table

Columns: Part, Who notices, How fast, Next.

- supervisor: who notices dead-man line; how fast 30 min; next manager card
- tick timer: who notices systemd, alarm; how fast 15 min; next alarm line, manager
- tester: who notices no verdict; how fast 60 min; next alarm, rerun once
- hub down: who notices role.skipped; how fast next tick; next log local, retry
- false alert: who notices manager `+1`; how fast next read; next tune pre-check
- false `met`: who notices next audit; how fast 1 day; next tester prompt card
- run too long: who notices 20 min cap; how fast 20 min; next kill, log, no retry

- Dead-man: the pre-check sends a `supervisor.clear` heartbeat each tick; `tools/worker-alarm` gets a line when none is newer than 30 min. Who watches the watcher: the alarm tool, which is plain code with no model.
- A tester run that finds no checks to run posts `unclear`, never `met`. The same card with `unclear` twice raises one manager card, so it is not ignored.
- Hub down: card 3 gives the audit log a local queue; events wait there and are sent on the next tick.
- The tester runs check commands from a merged PR. It runs them in a throwaway copy, without secrets in its environment, with the same rules as a worker run (no network beyond the local port, free high port).

## Research (global rule 7)

Community opinion: Reddit was checked by the router (r/sre and r/devops, #3032); the findings are below.

Practitioner and official pages (not community):
- https://sre.google/sre-book/monitoring-distributed-systems/ (page on what to alert on: symptoms a human must act on, few alerts)
- https://sre.google/workbook/postmortem-culture/ (owners and due dates for follow-up)
- https://docs.temporal.io/best-practices/worker-alerting (an idle queue false-fires a "no work" alarm; pair it with a demand signal)
- https://oneuptime.com/blog/post/2026-07-31-verify-postmortem-actions/view (a merged PR does not prove the fix works; verify it)

Reddit (r/sre, 3 threads, small sample, community opinion, two vendor posts discounted; #3032):
- Keep state outside the model: each event starts a fresh run that reads state, takes one step and exits. Matches our pre-check plus hub (cards 4, 5).
- Lock or idempotency key against conflicting runs. Matches the 30 min dedupe (cards 4, 6).
- Cap bulk actions per run (an AI triage pilot opened 186 tickets in the wrong scope). Added to card 5: at most 3 alerts per run.
- A clean re-check can mean the path was idle, not fixed. Added to card 6: a check that never exercised the changed path gives `unclear`, not `met`.
- Alert on rejected steps and timeouts, so a silent loop is not read as a hang. Covered by the 20 min cap and card 8 alarm.

Reddit (r/devops, "watch the watcher" query; #3032): no thread answered the dead-man switch question, so it gives no evidence for card 8. Two loosely related points, each from one low-score comment (weak evidence):
- Monitor each change for days before calling it done. Matches the tester's re-check after a merge (card 6).
- Savings or fixes that "go wrong quietly" need a per-item check, not an aggregate. Matches the per-card check in card 6.
The dead-man switch design rests on the official and practitioner pages above, not on Reddit.

GitHub search (web engine): not run yet; card 2 must run it before code and list any project found, each still subject to rule 6.

Choice: roles are our own small scripts plus a short model run, not a new agent framework. Reason: the roles need only the hub, the card text and the repo, which we already have.

## Phases

1. Plan and decision 0266 (this PR).
2. Card 2: role contract and hub kinds.
3. Card 3: audit log.
4. Card 4: supervisor pre-check.
5. Card 5: supervisor run.
6. Card 6: tester run.
7. Card 7: triggers and timers.
8. Card 8: dead-man alarm and review.

## Cards

Cards 2 to 8, in order. Each is one PR.

### Card 2: role contract and hub kinds
Files: modules/hub/contract/hub-api.json, modules/hub/stub/hub-stub.py, tests/hub/test_contract.py
Done when: the five kinds are accepted by stub and hub with their fields; an unknown field is refused with 400; the contract version is bumped; a mutant that drops `who_must_act` fails the test.

### Card 3: audit log
Files: modules/runner/role_audit.py (new, reuses the chain code of modules/comms-app/notes_chain.py), tests/test_role_audit.py (new)
Done when: events that cannot be sent wait in a local queue and go out next tick; a cut tail fails verify (a `.head` file as in 0264); one run appends one chained line with every audit field; an edited, cut or reordered line fails verify; a line with a write outside the allowed kinds is listed; mode is 0600.

### Card 4: supervisor pre-check
Files: tools/supervisor-precheck (new), tests/test_supervisor_precheck.sh (new)
Done when: no model run starts when nothing is stuck; a fixture with a stuck worker gives one trigger key; a repeat inside 30 min gives `role.skipped`; a mutant that drops the dedupe fails.

### Card 5: supervisor run
Files: modules/runner/start-supervisor-run (new), modules/runner/roles/supervisor.json (new), tests/test_start_supervisor_run.sh (new)
Done when: supervisor.json lists only read tools plus the hub and card-comment writes, and a test fails if it lists more; a fixture stuck state produces one `supervisor.alert` with who_must_act and evidence; the run has no write tool beyond the hub and card comment; a second run on the same cause posts no new alert; the 20 min cap kills a hung run; one run posts at most 3 alerts.

### Card 6: tester run
Files: modules/runner/start-tester-run (new), modules/runner/roles/tester.json (new), tests/test_start_tester_run.sh (new)
Done when: the tester has the same dedupe as card 4 (one run per card per 30 min); the run uses a throwaway copy, a free high port and no secrets in its environment, and a test fails if a secret variable is visible to a check; a card with `unclear` twice raises one manager card; a merged fixture card with a passing check gets `met` with the kept-output path; a failing check gets `missed` and one planner feed line; a card with no checks, or whose check never touches the changed path, gets `unclear`; the run edits no tracked file (checked by `git status`).

### Card 7: triggers and timers
Files: modules/clock/jobs.d (supervisor job), tools/route-merge-green-prs, tools/deploy-main, tests/test_role_triggers.sh (new)
Done when: a merge fires one tester trigger after deploy-main; the timer fires every 15 min; a storm of 10 merges makes at most one run per card. The unit is installed by the manager (gsu), listed under "Needs the manager".

### Card 8: dead-man alarm and review
Files: tools/worker-alarm, tests/test_worker_alarm.sh, wiki/howto/supervisor-and-tester.md (new)
Done when: a hub with no supervisor heartbeat for 30 min gives one `SUPERVISOR-DEAD` alarm line; 29 min gives none; the how-to has first-time steps; the how-to names the one-week review (count of alerts, false alerts, `missed` verdicts), and the card opens that review card as a follow-up.

## Order

Cards 2 and 3 touch different files and can run in parallel. Card 4 waits on 2, card 5 on 3 and 4, card 6 on 2, 3 and 4 (dedupe), card 7 on 5 and 6, card 8 on 5.

## Open questions

None block card 2. Model choice per role is set in card 5 and 6 and can change without a new plan.
