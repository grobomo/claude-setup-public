# Plan: supervisor and tester roles (#3869, part of #1728)
<!-- Index: Supervisor and tester roles: triggers, hub kinds, audit, failures, cards 2-8 (#3869) || proposed -->

Status: proposed 2026-12-28 (#3869, planner draft dl-120e41a6). Decision: 0266.

Card #3869 is the plan only. It builds nothing; cards 2 to 8 below build it, one PR each.

## Why

The manager reads every PR and watches every worker. Two jobs are done by one role and by hand: "is the system stuck?" and "does the merged change really work?". Both are slow when the manager is away. Two small roles split them off:
- Supervisor: watches, never changes code.
- Tester: re-checks a merged card against its own "Done when" line, never writes the fix.

Source request (manager data, evidence 1): a tester that "uses the todo app all the time like a user would: browses, makes test issues and test chats, and clicks through every flow" in a staging environment that mimics prod with fake data; and "a service above the pain responder" that raises issues when the pain responder does not fix something and looks for waste, unaddressed errors and missing features.

Neither role merges, labels, approves or touches secrets. Both write only hub events, hub cases and card comments, so a bad run cannot do harm. Nothing here pushes or pings the user (rule of 2026-12-28): the only user alerts stay hardware failure and Claude login failure, owned by the existing deadman and peer VPSes.

## Roles

Columns: Role, Reads, Writes.

- supervisor: reads ticks, hub, hub logs, pain cases, alarms, PRs; writes alert events and improvement cases
- tester: reads merged PR, card, repo, staging app; writes verdict event, hub case with screenshot path, note, daily summary page

Supervisor: one run per trigger (below). It lists what is stuck, says who must act, and posts one alert per cause. It does not restart anything.

Tester: two kinds of job. Job A is the merged-card re-check below. Job B is the app tester: it runs the todo app in staging with fake data and uses it like a user (cards 9 and 10). Job A: one run per merged card with a "Done when" or "Live check" section. It runs the checks in a throwaway copy on a free high port, and posts `met` or `missed`. It never edits the repo. A `missed` makes one P0 candidate for the planner, not for the manager (decision 0233).

Both run on the cheapest model that can do it (global "Subagent models": Haiku for reading logs, Sonnet for the tester's judgement).

## Triggers

Columns: Role, Trigger.

- supervisor: trigger every 15 min (clock tick)
- supervisor: trigger any alarm line due
- supervisor: trigger a pain case still bad after its runbook ran (the pain responder did not fix it)
- supervisor: trigger twice-daily review over hub logs
- tester: trigger PR merged on a worker card
- tester: trigger deploy-main finished
- tester: trigger daily app run in staging (job B)

- The supervisor tick is a plain timer that starts a short run only if the cheap pre-check (a script, no model) finds something. An idle system costs no tokens.
- One run per trigger key (role, card or cause). A second trigger for the same key within 30 min is dropped, so a storm makes one run.
- Pain-unfixed trigger: the pre-check finds a pain case whose runbook ran (hub shows the run ended) and whose signal is still bad at the next check. The supervisor raises one alert with the case id, the runbook that ran and the evidence. It never reruns the runbook.
- Twice-daily review: a run reads hub logs of the last 12 hours and looks for waste (repeated work, idle workers with cards queued), unaddressed errors (an error with no case) and missing features (the same gap hit twice). It files at most 3 improvement cases per review, each with evidence (log lines or case ids); with no evidence it files nothing. The cap and the evidence rule come from the r/sre findings below.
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
- staging start fails (RAM guard refuses, or start errors): who notices the tester run, which posts `unclear` with the reason; how fast at once, in the same run; next no app flow runs, one retry on the next daily run, and a second `unclear` in a row raises one manager card
- staging stop fails (container left over): who notices the stop script's own check that no container is left, and the next start, which refuses while one exists; how fast at once; next the start script removes the leftover by its run name and logs it, and if that fails the tester posts an alarm line (RAM is held until it is cleared)
- app-flow run SKIPs (exit 3) or hangs: who notices the tester, on the exit code or the 20 min cap; how fast at once for a SKIP, 20 min for a hang; next a SKIP is reported as `unclear`, never as passed; a hang is killed, staging is stopped, and no retry happens in the same day
- direct chat session: who notices the manager, who sees the chat fail to read the hub; how fast at once; next the chat only reads and acts through the hub, so a dead chat changes nothing and a supervisor run is never blocked (no shared lock); open a new chat

- Failure chain ends in self-healing parts, never in a push to the user: supervisor dead -> dead-man alarm line -> the watchdog repair run and the off-host peer VPSes restore it. Only hardware failure and Claude login failure reach the user, through the existing deadman. The tester's daily summary is a page to read, not a push. A manager card in the table above means a card on the board, not a ping.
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

GitHub search (web engine, run in this PR, #3869; search results, projects not opened, maintenance and license unverified; each still subject to rule 6 before any use):
- Supervisor: https://github.com/LINs-lab/SupervisorAgent (research code from an arXiv paper; a supervisor that watches agent interactions). https://github.com/Ricoledan/supervisor-multi-agent-system (example: supervisor routes to workers). LangChain supervisor docs: https://docs.langchain.com/oss/python/langchain/supervisor (routing pattern, not a monitor). Result: none watches a fleet and raises cases on unfixed pain; we build our own small script.
- App test bot: https://raw.githubusercontent.com/Significant-Gravitas/AutoGPT/master/.claude/skills/pr-test/SKILL.md (a Claude skill that tests a PR with docker compose, a browser agent and screenshots posted to the PR). https://github.com/openai/openai-testing-agent-demo (computer-use model with Playwright). Slack engineering view: agent tests are an exploratory layer beside deterministic ones: https://slack.engineering/agentic-testing-where-agents-fit-in-the-e2e-testing-stack/. Result: the pattern matches, but our tools/run-app-flow already drives a real browser deterministically; we reuse it and add a flow list.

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
9. Card 9: staging environment.
10. Card 10: app tester (browser flows).
11. Card 11: direct chat how-to.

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
Done when: supervisor.json lists only read tools plus the hub and card-comment writes, and a test fails if it lists more; a fixture stuck state produces one `supervisor.alert` with who_must_act and evidence; the run has no write tool beyond the hub and card comment; a second run on the same cause posts no new alert; a fixture pain case still bad after its runbook ran gives one alert and a case that is fixed gives none; the twice-daily review of a fixture hub log files at most 3 improvement cases, each with evidence, and files none when the log shows no waste or error; the 20 min cap kills a hung run; one run posts at most 3 alerts.

### Card 6: tester run (job A, merged-card re-check)
Files: modules/runner/start-tester-run (new), modules/runner/roles/tester.json (new), tests/test_start_tester_run.sh (new)
Done when: the tester has the same dedupe as card 4 (one run per card per 30 min); the run uses a throwaway copy, a free high port and no secrets in its environment, and a test fails if a secret variable is visible to a check; a card with `unclear` twice raises one manager card; a merged fixture card with a passing check gets `met` with the kept-output path; a failing check gets `missed` and one planner feed line; a card with no checks, or whose check never touches the changed path, gets `unclear`; the run edits no tracked file (checked by `git status`).

### Card 7: triggers and timers
Files: modules/clock/user-jobs.d (supervisor job and manifest; it needs gh and the claude account, lesson 2528), tools/route-merge-green-prs, tools/deploy-main, tests/test_role_triggers.sh (new)
Done when: a merge fires one tester trigger after deploy-main; the timer fires every 15 min; a storm of 10 merges makes at most one run per card. The job runs from the clock user lane with no gsu step: nothing that keeps the office running waits on an approval (rule of 2026-12-28). A test fails if the job file sits in jobs.d.

### Card 8: dead-man alarm and review
Files: tools/worker-alarm, tests/test_worker_alarm.sh, wiki/howto/supervisor-and-tester.md (new)
Done when: a hub with no supervisor heartbeat for 30 min gives one `SUPERVISOR-DEAD` alarm line; 29 min gives none; the how-to has first-time steps; the how-to says the daily tester summary is a page and the alarm line goes to the watchdog and peer VPSes, with no push to the user; the how-to names the one-week review (count of alerts, false alerts, `missed` verdicts), and the card opens that review card as a follow-up.

### Card 9: staging environment
Files: modules/staging (new: start and stop scripts, seed script, README), tests/test_staging_seed.sh (new)
Done when: per decision 0237 (CI first, then on-demand rootless podman, started per run, never kept running, RAM guard) one start command and one stop command bring up the todo app on a fake board with fake data from a seed script; the seed is repeatable (two runs give the same board); no real token, hostname or customer text is in the seed (leak scan passes); after stop no container is left; a mutant that makes the seed read the live board fails.

### Card 10: app tester (job B)
Files: modules/runner/start-tester-run, modules/runner/roles/tester-app-flows.json (new), tests/test_tester_app_flows.sh (new)
Done when: the tester starts staging (card 9), runs tools/run-app-flow on a flow list that opens a case, chats, uses sticky notes, Summarize and Verify, then stops staging; each failing step makes one hub case with the screenshot path from run-app-flow; a SKIP (exit 3) is reported as `unclear`, never as passed; a passing run files nothing; the daily summary is written as a page, with no push; a mutant flow with a missing button fails with a case.

### Card 11: direct chat how-to
Files: wiki/howto/direct-chat-with-manager.md (new)
Done when: the how-to shows a manager chat session that reads hub state (cases, alerts, verdicts), acts only through the hub so each action is audited in the role audit log, and never blocks a supervisor run (no lock shared with the run; a test or a written check shows a run starting while a chat is open).

## Roles against the as-is parts

Source: [wiki/howto/agent-org-chart.md](../howto/agent-org-chart.md). One owner per duty; the new roles add a duty and replace nothing, unless said.

- Watching that workers and timers run: owner stays the watchdog (checks every 5 min, repair run after 2 fails) and the deadman (the outer check). The supervisor does not repeat these checks. It raises a case only when a case stays bad after its runbook ran. Replaces: nothing. Leaves alone: both.
- Triage of watchdog alarms: owner stays the alarm-agent (L2 triage). The supervisor sits above it and acts only when the alarm-agent's runbook ran and the pain stays. Replaces: nothing.
- Parts that went silent: owner stays check-silent-parts (daily, 7 days with no master-log line). It also covers the supervisor job as one more part; the fast check of the supervisor is the dead-man alarm in card 8. Replaces: nothing.
- No manager session running: owner stays check-manager-session. The supervisor never reads or restarts a session. Replaces: nothing.
- 24 h QA status notes: owner stays qa-notes. Tester job A reads a card's "Done when" after merge; qa-notes posts status. Different duty. Replaces: nothing.
- Re-check of a merged change, and use of the app like a user: new duty, owner is the tester. No as-is part does it.
- Finding waste, unaddressed errors and missing features: new duty, owner is the supervisor review. No as-is part does it.
- Each new part gets its own entry in the org chart in the PR that builds it (tests/test_agent_org_chart.sh fails otherwise).

## Order

Cards 2 and 3 touch different files and can run in parallel. Card 4 waits on 2, card 5 on 3 and 4, card 6 on 2, 3 and 4 (dedupe), card 7 on 5 and 6, card 8 on 5, card 9 on 2, card 10 on 6 and 9, card 11 on 5.

## Open questions

None block card 2. Model choice per role is set in card 5 and 6 and can change without a new plan.
