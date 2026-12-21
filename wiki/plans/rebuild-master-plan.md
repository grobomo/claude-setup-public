# Plan: rebuild master plan (#1728)
<!-- Index: Rebuild master plan (#1728) || Root causes, hub, clock, deadlines, pain, claude -p runner, continuity, phases -->

Status: draft, 2026-12-20. The walkthrough goes on #1728 first. Start only if the user agrees: nothing is built before that. Once accepted, this plan supersedes [pipeline-rebuild-1420.md](pipeline-rebuild-1420.md); the tools it built stay in use until a phase below retires them. A decision record follows the walkthrough. A fresh subagent reviewed this draft (15 findings, all applied).

## Summary

In short:

- The problem: one fact lives in many places with many writers; parts talk through files, flags and comment wording; one long manager session holds all authority; alarms have no owner; nothing tracks time; fixes ship without a whole-path test (RC1-RC10, section 3).
- The design: one hub (a small API over one database) owns every fact. A clock rings every 15 min and checks deadlines. Every task and promise has a deadline at 2x its estimate. When something feels wrong, a pain signal opens a case with an owner and a fix-it script (a runbook). Each task is one short `claude -p` run, briefed from the hub journal and the last handoff notes, so the runs feel like one session. Hooks follow a per-role policy, and watchers sit out of reach of what they watch.
- The build: the old parts are replaced one at a time while they keep running (the strangler approach), in phases P0-P7, about 30 days of work; deadlines are 2x the estimate, the last one 2027-02-18.
- The limit: the main host stays a single point of failure for now; the target is the hub back within 60 min of the alert (section 9).
- Nothing is built until the user agrees.

## 1. What the user asked

From the #1420 comment that opened #1728 (2026-12-20 12:57 CST):

- R1: break each problem we had into root causes.
- R2: describe the ideal system and how its parts interact.
- R3: a central API server, like Kubernetes, that all agents talk through.
- R4: a central clock that rings every 15 minutes, so every agent feels time pass.
- R5: a deadline on every task, and a reminder service that checks in before and after it.
- R6: pain signals. Agents raise pain when something feels wrong (for example repeated failures), sensors in every part raise pain too, and a pain responder acts on it.
- R7: timers on system or user cron, depending on whether Claude may change them without sudo.
- R8: everything automated and resilient, with no single point of failure.
- R9: no long-running Claude Code session. System timers start one `claude -p` run per task, with continuity and memory between runs.
- R10: hooks still control and monitor behaviour.
- R11: walk the user through each step before building, then one sub-plan per phase.
- R12: good systems and processes are the main goal.

From the user's chat messages of 2026-12-20 (from about 17:57 CST):

- R13: "can you find a way to utilize the other agents to help you write the master plan?" (section 14)
- R14: "disable all plugins and skills youre not using and find a way to keep context low" (6.5)
- R15: "write session notes when convo gets full and then clear and start fresh instead of letting auto compact run" (6.5)
- R16: "lets adapt the context-reset code to fit our new plan, to help the multiple claude -p prompts feel like one continuous session. i was happy with the context reset functionality when i used it" (6.5)

## 2. What went wrong

Counts from this repo and host, 2026-12-20 (evidence: kept-output/20261220-132431-sxKXv3.txt in the state dir):

- 1072 lessons, 146 decision records, 31 RCAs, 183 tools, 70 module dirs, 54 user timers, 47 files that start `claude -p`.
- 299 commits since 2026-12-18, 36 of them about alarms, alerts or watches.
- Lessons by topic (file names): tests and fixtures 110; hooks, gates, denies and guards 73; merges, batches and rebases 33; CI and flakes 32; twin cards, columns and labels 27; idle, starved, wake and standby 22; alarms and watchdogs 21; sudo and gsu 19; secretary and replies 13.

Three failures today show the pattern (times CST).

1. The manager sat idle for 7 hours. Its turn ended at 05:18:23 and the Stop hook set the idle flag. 8 seconds later a headless `claude -p` claim check ran a prompt hook that deletes the idle flag on every prompt, its own or not. Without the flag the wake timer exits without a log line. 1376 `claude -p` runs happened from 05:00 to 12:59, so the flag never lasted. The user's Wake tap at 12:35 hit the same silent exit. Four protected PRs waited 5 to 7 hours, and the merge sweep refused them 871 times (all on 2026-12-20, up to 12:44). Evidence: kept-output/20261220-124123-HaM4d9.txt, 20261220-124108-Rd4f9O.txt, 20261220-124108-97wTWE.txt, 20261220-124215-3PoyvX.txt, 20261220-143812-0HubRJ.txt.
2. OK reviews were blocked. At 07:29 a merged card (B10, PR #1497) added `pr review` to the raw gh deny hook, but no tool posts an OK review yet, and tier S PRs merge only on that review. Evidence: kept-output/20261220-124755-QFBdb2.txt.
3. The board showed the wrong card in Now. A timer (#545) guesses the manager's task line every 5 min with one Haiku call on the last 40 entries of its newest transcript. Today it set the line to #1420 four times (13:20, 14:10, 14:40 and 14:55); the 13:20 and 14:10 lines name plan work for #1728. The board puts exactly the cards named by fresh task lines in Now, so #1420 showed there, and the user asked why. The state was guessed from activity, not declared (RC1, RC2). Evidence: kept-output/20261220-150932-fsuNQI.txt, 20261220-155520-cmkpDd.txt.

The first two came from fixes that were right on their own. Nothing tested the whole path: an idle manager plus headless runs, or a review step plus the new deny rule. The third shows state guessed instead of declared.

The old plan has 17 steps: 13 "built", 3 "built, part", 1 "built, move not confirmed". Its 4 h acceptance run has not passed, and the user still sees idle workers and silent failures. Built is not the same as working.

## 3. Root causes

Each root cause: what it is, the evidence, and what the new design does about it. RCA numbers point to [wiki/rca/](../rca/README.md).

- RC1, no single owner of state. The same fact lives in many places (board columns, labels, task-line files, flag files, the secretary DB, status files), and several writers change each one. Evidence: RCA 0014 ("Now" had four writers), 0022, 0006, 0007, 0003. Design: one store, the hub, owns each fact, with one writer per field. The board becomes a projection of the hub.
- RC2, coordination by side effects and text conventions. Parts talk through files, flags, comment wording and labels, not typed messages. A missing or reworded line breaks a reader without a sound. Evidence: RCA 0011, 0016, 0017, 0020, 0025, and today's idle flag. Design: typed objects and events in the hub API. Unknown or malformed input is rejected loudly.
- RC3, hooks are global and blind to the caller. A hook written for the manager runs for every `claude -p` run too. Evidence: today's idle flag (mark-board-working.sh), RCA 0009, 0026. Design: every run carries a role, and one hook dispatcher applies a per-role policy table that has fixture tests.
- RC4, authority and continuity sit in one long-running manager session. When it sleeps or loses context, reviews, replies and merges stop. Evidence: today's 7 h idle; on 2026-12-19 the manager ran 156 hand-merges and 167 approve-pr calls (old plan data). Design: no manager session. Its jobs become tasks that any runner can take, and continuity lives in the hub journal.
- RC5, detection without response. Alarms fire, but nobody owns them and nothing checks that they cleared. Evidence: the digest alarm is 19 h old today; RCA 0026, 0027, 0028, 0030; 36 alarm commits in 2 days. Design: every pain signal opens a case with an owner, a deadline, a runbook and an escalation path.
- RC6, no sense of time. Tasks have no deadlines, and nothing notices a task that has not started or is late. Evidence: RCA 0029 (a PR open 9.6 h against a 4 h limit), 0030, and today's 5-7 h PR waits. Design: the clock, a deadline on every task and promise, reminders, and pain when late.
- RC7, no end-to-end tests of real paths, limits and environments. Unit tests pass on tiny data; real paths fail on size, environment or timing. Assumptions about tools are not verified, and fixes ship through the pipe they repair. Evidence: RCA 0001, 0002, 0004, 0008, 0012, 0013, 0015, 0018. Design: scenario tests in containers with a fake clock, fake gh and fake claude. Each RCA becomes a scenario, and canary probes run on the live system.
- RC8, no capacity model. Runs start without checking RAM, usage limits or GitHub rate limits. Evidence: RCA 0031 (gh shims ran out of memory, down 70 min), 0021, 0010, 0018; the host has 2462 MB RAM and 2 CPUs. Design: a limiter admits work only when capacity exists.
- RC9, complexity by accretion, and rules kept as prose. Each problem added a tool, a timer, a hook or a lesson, and little was removed. Prose rules are followed differently from run to run. Evidence: 183 tools, 54 timers, 1072 lessons, 73 lessons about hooks and guards; RCA 0005, 0022. Design: subtract while building. A rule that matters becomes a hook row or a test, not a lesson.
- RC10, done means merged, not working. A step counts as done when its PR merges, not when the live system meets its target. Decisions were not checked against goals (RCA 0021: a 90% weekly usage cap shipped, and "Nobody asked the user whether a reserve was wanted"). Evidence: the old plan's 17 steps are built but acceptance has not passed. Design: done means a live end-to-end test passes and the metric holds for 3 days.

## 4. RCA map

Each RCA, its root causes, and the part of the new design that would have caught it.

- 0001 since-mark stuck: RC7, RC5. Scenario tests, stale-mark sensor, hub.
- 0002 log CA cert empty: RC7. Scenario tests (roles tested together).
- 0003 relay double post: RC1. Hub leases, scenario tests.
- 0004 e2e AppArmor: RC7. Container scenario tests.
- 0005 ship push race: RC9, RC7. Merger, scenario tests.
- 0006 Verify parked as backlog: RC1, RC2. Hub, sync.
- 0007 status line drift: RC1, RC2. Hub, sync.
- 0008 chat.js comment cut code: RC7. Scenario tests.
- 0009 handoff archived on compact: RC3, RC4. Role hooks, runner journal.
- 0010 secretary DB locked: RC1, RC8. Hub, scenario tests.
- 0011 react posted as text: RC2. Hub typed objects, ingest.
- 0012 screenshot check one failure per ship: RC7. Scenario tests.
- 0013 long reply cut: RC7, RC8. Scenario tests, typed API.
- 0014 Now column four writers: RC1. Hub, sync.
- 0015 log receiver wiped: RC7. Scenario tests.
- 0016 placeholder reply posted: RC2. Hub typed objects, ingest.
- 0017 closing note hid ask: RC2, RC1. Hub, sync.
- 0018 route-prs argv too long: RC7, RC8. Scenario tests, limiter.
- 0019 push-only workflow broke main: RC2, RC7. Merger verdict bound to the head sha, and the named checks must have run and passed on that sha (its head looked green only because the checks were skipped).
- 0020 router crash on empty limit: RC7, RC2. Hub typed objects, scenario tests.
- 0021 workers idle on usage cap: RC8, RC10, RC5. Limiter, pain.
- 0022 manager off the Now card: RC1, RC9. Hub, sync, role hooks.
- 0023 auto-review saw body only: RC2, RC7. Merger verdicts, scenario tests.
- 0024 status blocks vanish: RC7, RC5. Scenario tests, sync.
- 0025 screenshots never read: RC2, RC1. Ingest.
- 0026 reflection refused bare fence: RC3, RC5. Role hooks, pain.
- 0027 refused review stuck PR: RC5, RC2. Merger, pain.
- 0028 remote work not saved on stop: RC5, RC7. Runner journal, pain.
- 0029 worker PR open 9 h: RC7, RC6. Deadlines, scenario tests, pain. Its two causes: no worker has a browser (#694), so browser checks go only to a slot that has one; fix runs went past MAX_FIXES=2, so the attempt limit lives in the hub (6.3), not in each tool.
- 0030 PR 1015 protected head moved: RC5, RC6. Merger, deadlines, pain.
- 0031 gh shim loop OOM: RC8, RC7, RC5. Limiter, watchdog and deadman, scenario tests.

## 5. Rules of the design

Named Rule 1-11 so they do not clash with phases P0-P7. "Global rule N" means the user's standing rules.

- Rule 1: one store and API, one owner per field.
- Rule 2: typed messages; unknown input is rejected loudly.
- Rule 3: every task has an owner, a lease, a deadline and a heartbeat.
- Rule 4: every pain signal has an owner, a deadline, a runbook and an escalation path.
- Rule 5: one short, stateless `claude -p` run per task; continuity lives in the store.
- Rule 6: role-aware hooks; policy is data, with tests.
- Rule 7: watchers sit out of reach of what they watch.
- Rule 8: a limiter admits only what capacity allows.
- Rule 9: done means the live end-to-end test passes and the metric holds for 3 days.
- Rule 10: subtract; every phase retires old parts.
- Rule 11: time is visible to every run.

## 6. The parts

### 6.1 Hub (R3)

One small API server with one store. Every agent and service reads and writes through it.

How: SQLite in WAL mode behind a stdlib Python HTTP API on a Unix socket. SQLite fits one host with few writers: "For device-local storage with low writer concurrency..., SQLite is almost always a better solution", and in WAL mode "readers do not block writers and a writer does not block readers". Not Kubernetes itself: k3s needs 2 cores and 2 GB and uses about 1.6 GB on its own, and this host has 2462 MB. We borrow the Kubernetes ideas, not the software:

```
Kubernetes     here
API server  -> hub API
etcd        -> SQLite (WAL)
controllers -> clock, dispatcher,
               responder, sync
kubelet     -> runner
Lease       -> task lease
probes      -> heartbeats
Job         -> task and its runs
watch       -> GET /events?after=N
```

Objects: agent, task, run, lease, deadline (a promise is a deadline the user sees), event, message, journal entry, pain signal, case, verdict. Every write adds an event, and parts follow the event list (long-poll), like a Kubernetes watch.

Agents talk to each other only through hub messages, never through files, flags or comment wording. A message to a task lands in the brief of that task's next run; an urgent one (a user reply, a Wake tap) starts a run at once.

Why not keep the router and the secretary as the hub: today they are two halves of one, and neither holds the work. The secretary is a SQLite store with a claim gate, but only for user messages, and its one reader is the manager session; while that session slept, 86 items waited, the oldest 440 min (kept-output/20261220-124215-3PoyvX.txt). The router reads board labels and columns that several writers change (RCA 0014), and it knows nothing of leases or deadlines. On 2026-12-19 workers were busy 12% to 54%, and 96 P0 cards could not start because each waited on its own open PR (old plan). The hub keeps the secretary's store and claim gate and the router's slot logic, and adds tasks, leases, deadlines, pain and messages between all agents.

Access: local parts use the Unix socket with a token per agent. Remote workers reach it over an SSH-forwarded socket (mTLS only if the P1 sub-plan finds a need). The hub runs as its own system user (needs a gsu approval).

Resilience: systemd restarts it (`Restart=always`, `StartLimitIntervalSec=0`, a negative `OOMScoreAdjust=`; 6.12), with a watchdog ping; a backup each tick (SQLite online backup) goes to the VPS; P7 adds a restore drill on the VPS, and failover waits for a later phase (section 9). The hub expires stale leases on every call, not only at ticks.

### 6.2 Clock (R4)

A bell every 15 minutes: a root-owned systemd timer with `OnCalendar=*:0/15`, `Persistent=true` (a bell missed while the host was down rings at boot) and `AccuracySec=1s` (the default is 1 min). Each tick:

1. writes a tick event;
2. scans start-by times, heartbeats, due times and leases;
3. sends reminders and raises pain;
4. pings the deadman (6.7).

How runs feel it: every brief starts with a time banner (now, the task's deadline, time left, open promises, and how long the oldest user item has waited). During a run, a PostToolUse hook adds one short line when a new bell has rung or a new message has come in, for example "Bell 14:15. Task due 14:30, 15 min left. 1 new user reply." This is how a run feels time pressure.

### 6.3 Deadlines and reminders (R5)

Every task gets four limits, borrowed from Temporal's activity timeouts: start by, heartbeat interval, due at, and a hard stop (the runner kills the run with `timeout`). Plus an attempt limit.

Defaults, my choice (the user may change them): a reply to the user starts within 10 min and is done within 30 min; a review within 60 min; a build card within 4 h.

Reminders: at 50%, 80% and 100% of the time the clock sends a message to the task. A running task sees it at once, on the PostToolUse hook line; a task that is not running sees it at the top of its next brief. At 100% the clock also raises pain, and at 2x the user hears about it.

Promises: when a reply says "Deadline: X by HH:MM", ingest records a promise with that time, and the clock checks it like any task.

Done is checked by code, not taken from the run: the PR merged, the reply posted, the test passed. So a deadline cannot reward a shortcut.

### 6.4 Pain (R6)

A pain signal has a source, a kind, a severity, a subject, evidence and a fingerprint (to merge repeats).

Sensors:

- every part: a heartbeat plus a progress counter (tool calls, commits, journal lines) to the hub; the clock raises pain for a part that goes quiet, and for a run whose counter stops while its heartbeat goes on;
- agents: a `pain raise` tool, with the rule "raise after 2 identical failures";
- hooks: failure counters and deny hits;
- systemd: `OnFailure=` on every unit;
- clock: late starts, missed heartbeats, past-due tasks and promises, expired leases;
- resources: RAM, swap, disk, OOM kills;
- flow: no merge in N h, a free slot while startable work waits, a user item older than 30 min, a missed wake, CI failure rate;
- the deadman (6.7).

Responder, plain code (not an LLM):

1. Merge repeats by fingerprint. Grouping and inhibition (Alertmanager's ideas) wait for the P3 sub-plan, if the counts show a need.
2. Open a case with an owner and a deadline.
3. Run the runbook for that kind, then check that the sensor clears.
4. If it does not, start a `claude -p` diagnosis run (30 min deadline).
5. If the case is still open, tell the user, at most 3 times a day (my default; Google SRE: "Every page should be actionable").
6. The same fingerprint 3 times in 7 days opens an RCA card.

The clock checks the responder's own heartbeat each tick. A stale one goes to the watchdog (6.7), which restarts it; if it stays stale, the user hears, because the responder cannot handle its own case.

### 6.5 Runner and memory (R9)

Dispatcher: a user timer, plus hub events, picks ready tasks by priority and deadline, asks the limiter, and claims a lease.

run-task builds the brief (the task, its last journal entries and handoff, messages, the time banner, the role's rules), then runs one command in its own memory cage (split here for width):

```
systemd-run --user --scope
 -p MemoryMax=$MEM
 -p TasksMax=$TASKS
 timeout --kill-after=60 $LIMIT
 claude -p "$BRIEF"
 --output-format json
 --json-schema "$HANDOFF_SCHEMA"
 --permission-mode ...
 --max-budget-usd ...
 --allowedTools ...
```

The run's environment carries CLAUDE_ROLE, TASK_ID, RUN_ID and HUB_SOCKET. The runner, not the model, sends heartbeats while the run lives. Afterwards it checks `is_error` and the structured output, writes the handoff to the journal, sets the task state and releases the lease. The handoff schema: status (done, continue or blocked), summary, next step, questions for the user, evidence paths, and pain (anything that felt wrong).

Every GitHub write goes through the hub outbox with an idempotency key (task id plus step name), so a retried run cannot post the same reply twice (RCA 0003).

No `--resume` or `--continue`: each run starts fresh. Claude's docs call passing results into a fresh prompt "often more robust than shipping transcript files around".

Memory:

- short term: the task journal in the hub;
- long term: the repo, wiki, lessons and decision records;
- checkpoints: commits on the task branch.

Continuity (R14-R16), adapted from the user's context-reset project (read with gh api, 2026-12-20). It keeps two layers on purpose, and so do we:

- SESSION_STATE: written by code, not the model, from the run's transcript JSONL (tools, files, errors, the last messages), capped at about 8k tokens. context-reset builds it from the last ~500 transcript lines.
- Handoff: the run's own curated notes (the handoff schema above), like context-reset's TODO.md.

Each `claude -p` run is briefed from the hub journal plus its task's last handoff and SESSION_STATE, so a chain of runs feels like one session. Long runs (planner, diagnosis) do not wait for auto-compact: a hook reads the transcript usage (input, cache read and cache creation tokens of the last assistant message), and at about 70k it tells the run to write its handoff and finish; the runner then starts a fresh run from it. Auto-compact (decision 0036, 120k window) stays the safety net. Code taken from context-reset gets a vetting review (global rule 6) first.

Base cost per run, the context diet (measured 2026-12-20, about 18:20 CST): a fresh session started at about 45k tokens (44,991 on the first turn in this repo); with unused tools, skills and plugins off it is 17.8k, about 21k with the SessionStart facts. Evidence: kept-output/20261220-181257-Y28TdM.txt. Workers get the same settings through the P4 sub-plan.

Roles that use an LLM: secretary (replies), reviewer, builder, planner, diagnosis, reporter. Plain code: merger, sync, clock, dispatcher, and responder steps 1-3. The manager's jobs (reply, review, plan, decide) become task types; decisions still get decision records.

Slots: each slot runs as a worker account (the P4 sub-plan maps them). About 3 slots on this host, measured in P0; VPS slots register with the hub.

### 6.6 Hooks (R10)

One hook dispatcher reads CLAUDE_ROLE and looks up a policy table: role, event and tool pattern map to allow, deny, add context, or count. The table is data in a local file, with fixture tests, and the hook path never calls the hub, so a hub outage cannot block every tool call, including the repair. An unknown role gets a safe default. Deny hooks set `onFailure: "block"`, so a crashed hook cannot let a call through. A CLI without `onFailure` would let calls through instead, so the runner checks a pinned minimum CLI version, a scenario test runs a crashing hook, and no run passes `--bare` (it skips hooks). Hooks are also sensors: deny hits and hook errors go to a local pain spool first, and the hub reads it. No idle flags at all: the runner knows what runs.

### 6.7 Watchdog and deadman (R8)

Watchdog: a root timer every 5 min checks hub health, the last tick (under 25 min old: one missed tick plus 10 min), the responder, slots, disk and RAM. It restarts the hub and the responder. If the hub is down, it writes pain to a local spool that the hub reads on restart.

Deadman: off the box, on VPS A. The clock pings it each tick; no ping for 35 min (two missed ticks) means it alerts the user on GitHub and on a second channel that does not need GitHub (the P2 sub-plan picks it). First a small script, maybe healthchecks later (after a global rule 6 review). It needs a GitHub token on the VPS (an approval). The main host also watches the VPS, so each watches the other.

### 6.8 Ingest and replies

The secretary's collect step becomes the ingest controller: each new user comment, reaction or app tap becomes a message plus a reply task (due in 30 min). The claim gate stays. A Wake tap becomes an event that starts a dispatch at once. Replies still go out only through the secretary tools.

### 6.9 Merger

One merger, plain code (today's route-merge-green-prs). It reads verdicts from the hub, each bound to the PR head sha. The OK review becomes a reviewer task due in 60 min, not a manager step.

### 6.10 Sync and status

Sync is the only writer of board columns and labels: it projects hub state onto the board (P6). One status page in the comms app, built from the hub: tasks, deadlines, cases, slots. Timers fold from 54 to about 10.

### 6.11 Tests

Scenario tests in podman containers with a fake claude, fake gh and a fake clock. P1 builds this harness. Each phase adds the scenarios for the RCAs it touches (each fails on the old design and passes on the new one), so all 31 are covered by P6, not written up front. Canary probes on a private test issue: post a comment, expect a reply before its deadline. Shadow mode before each cutover: the new part runs beside the old one and the results are compared. A break-glass path (the old manual tools) stays until P6.

### 6.12 Limiter

Admits a run when a slot is free, free RAM is above a floor, and the GitHub rate limit has room. Replies to the user go first. Podman scenario tests take a slot too. Its numbers come from the P0 measurements.

A RAM check at the start cannot stop out-of-memory kills, because runs keep growing (RCA 0031). So each run gets its own `MemoryMax=` and `TasksMax=` scope (6.5). The hub, clock and watchdog get a negative `OOMScoreAdjust=` and `Restart=always` with `StartLimitIntervalSec=0`, because `Restart=on-failure` treats earlyoom's SIGTERM as a clean exit (RCA 0031).

No usage gate and no reserve (decision 0072) unless the user asks for one. When a run fails on the usage limit, ready tasks wait for the reset, and the user gets one plain notice: "Out of usage until HH:MM".

Missing data (RCA 0020: an empty usage value crashed the router):

- no free slot or lease: blocks (fail-closed);
- RAM reading missing: runs go, the scope still caps them (fail-open, plus pain);
- GitHub rate data missing: runs go, writes retry from the outbox (fail-open, plus pain);
- usage reset time missing: the notice says "reset time unknown" (fail-open).

A run refused while usage quota is left raises pain.

## 7. How the parts interact

```
 user (phone)
   |  GitHub issues / app
   v
 [ingest] --events--> [HUB]
                     store+API
 [clock 15m] -tick->  |  ^
   scan deadlines     |  | lease,
   -> reminders       |  | heartbeat,
   -> pain            |  | journal
 [pain responder]<----+  |
   runbook / claude -p   |
   / escalate to user    |
 [runner] ---------------+
   claude -p per task
   hooks: role policy,
   time banner, sensors
 [merger] -> GitHub PRs
 [sync] -> board columns
 [watchdog root]
 [deadman on VPS]
```

Flow A, a user comment:

1. Ingest sees it and writes a message plus a reply task (start by +10 min, due +30 min).
2. The dispatcher claims a slot; the runner starts `claude -p` with role secretary.
3. The run reads the thread, replies through the secretary tool, and returns a handoff.
4. Not started in 10 min: the clock raises pain, and the responder checks the limiter and slots. Past due: the user hears why.

Flow B, a run dies:

1. Heartbeats stop; the lease expires at the next hub call or tick.
2. The task goes back to ready; the next attempt starts from the journal.
3. After 3 attempts the responder opens a case.

Flow C, a worker PR:

1. A builder run pushes a PR; its handoff names the PR.
2. CI runs, and a reviewer task (due in 60 min) is created.
3. The reviewer writes a verdict for the head sha.
4. The merger merges on a passing verdict, and sync moves the card.

Flow D, the clock stops:

1. No tick for 25 min: the watchdog restarts the timer and raises pain.
2. No ping for 35 min (two missed ticks): the deadman on the VPS alerts the user.

Flow E, an agent keeps failing:

1. After 2 identical failures the run calls `pain raise` (a hook counter does it too).
2. The responder opens a case: owner = the role, due in 30 min.
3. Runbook: one retry with the error in the brief, then a diagnosis run.
4. Still open: the user hears once, with the evidence.

## 8. System vs user timers (R7)

- System units (unit files root-owned; Claude cannot change them without a gsu run): clock, watchdog, hub service. The hub and clock run as the hub's own user; only the watchdog runs as root, because it restarts the hub. These are the watchers, kept out of reach of what they watch (Rule 7).
- User units (Claude may tune them): dispatcher, reports, cleanups.

Why systemd timers rather than cron: both are installed (cronie 1.7.0 and systemd 257). systemd gives catch-up after downtime (`Persistent=`), logs in the journal, `OnFailure=` for pain, and the same root and user split (system units, and user units kept running by linger). We already run 54 user timers, so nothing new gets installed. The request said cron. Cron would cost three things: no catch-up for runs missed while the host was down, no `OnFailure=` (a failed job raises no pain), and no per-job memory limit. Question 4 asks.

## 9. No single point of failure (R8)

Honest limit: the main host stays a single point of failure, in this plan and after P7, so R8 is not fully met yet. Recovery-time target: the deadman alerts within 35 min of the last tick, and the hub runs again on the VPS from the last tick's backup within 60 min of the alert, losing at most 15 min of data (one tick). P7 delivers that alert and a tested restore drill, not automatic failover: a standby that takes over without a fence could become a second writer. Real failover (an epoch fence on every hub write plus a promotion runbook) is a later phase, P8, planned only after P7's drill works.

- Hub crash: systemd restart, watchdog, a backup each tick; restore on the VPS in P7.
- Clock stops: `Persistent=` catch-up, watchdog, deadman.
- A run dies: its lease expires and the task runs again.
- Out of memory: each run in its own memory scope; the hub, clock and watchdog protected (6.12).
- Merger dies: it is stateless and idempotent; the next run picks up.
- GitHub down: outbox and retries; the deadman's second channel.
- Usage limits: no reserve (decision 0072); tasks wait for the reset, and the user gets one notice.
- The manager session: gone.

If both hosts are down at once, nobody alerts. The P7 sub-plan decides on a third watcher off both hosts: a hosted check (healthchecks.io, after a global rule 6 review) or a scheduled GitHub workflow.

## 10. Phases

Durations are targets and get revised after P0. Each phase starts with its own reviewed sub-plan. Workers build the new parts through today's pipeline. The freeze holds only cards that touch a part being rebuilt or retired; all other cards keep running, so workers stay busy. Its cost: the held cards wait up to about 4 weeks; P0 lists them on #1728.

Pipeline speed (gh, 2026-12-20 18:28 CST; evidence kept-output/20261220-182818-gaVvJU.txt): 107, 163 and 112 PRs merged on 12-18, 12-19 and 12-20 (the last day up to 18:28), a median of 43 min from open to merge (last 500 merges), and 13 open PRs. Merging is not the bottleneck; the soak days are. P5 moves 6 roles with 3 clean days each, so it takes 18 days even with the next shadow overlapping.

Target dates if agreed on 2026-12-20 (each day of delay moves them a day): P0 12-21, P1 12-24, P2, P3 and P4 12-28, P5 12-29 to 01-15, P6 01-17, P7 01-19. That is about 30 days; deadlines at 2x, the last 2027-02-18.

- P0, freeze, spike and baseline (1 day). Build only the two #1420 P0 fixes (wake path, OK-review tool); freeze the cards that touch parts being rebuilt or retired. Measure RAM and CPU per `claude -p` run at 1 to 4 at once. Spike: which hooks fire under `-p`, the environment hooks see, whether a hook can trigger the 70k handoff (6.5), the per-run memory scope, `--json-schema`, which run cap works under our login (`--max-turns` is not in `--help`; `--max-budget-usd`), permission prompts, exit 143 on timeout, usage per run. Record today's metrics as the baseline. Exit: a spike report on #1728 and the P1 sub-plan.
- P1, hub and the scenario harness (2-3 days). Exit: API contract tests pass; the podman harness (fake claude, fake gh, fake clock) runs the first scenarios; 1000 parallel claims give one winner each; kill -9 during writes, then `integrity_check` passes; a backup-restore drill works.
- P2, clock, deadlines and deadman (2 days). Exit: fake-clock scenarios give one reminder per threshold and one pain signal each; 4 ticks an hour for 24 h; a stopped clock brings a deadman alert within 35 min on both channels.
- P3, pain (2 days). Exit: each RCA scenario written so far opens one case with the right owner and runbook; a flood of 100 signals opens 1 case; the 3-a-day cap holds.
- P4, runner, journal, continuity layer, limiter, role hooks, ingest, and a one-time import of the board into the hub (4 days). Exit: a task that needs 3 runs finishes through the journal and handoffs; kill -9 on a run leads to lease expiry on the next hub call, a retry, then a signal to a stand-in pain receiver (the real responder comes in P3); the hook policy tests pass in shadow mode; the imported cards match the board.
- P5, move roles over one at a time (18 days). Order: replies, review and OK, merges, builds, planning, reports. Each move: shadow, cut over, retire the old part, then 3 clean days; the next role's shadow runs during those 3 days. Targets: reply p95 under 30 min, OK to merged p95 under 60 min, workers busy 80% or more, no user item older than 60 min.
- P6, board as a projection; retire the old system (2 days). Retire the manager session, flag files, wake timer, router, task-line files and most timers. Exit: one writer per field (audited), about 10 timers, no long-running claude, all scenarios green.
- P7, restore on the VPS (2 days). Exit: with the main host stopped, the VPS alerts within 35 min, and a restore drill brings the hub back on the VPS within 60 min of the alert.
- P8, failover (later, its own plan after P7's drill; not in the dates above): an epoch fence on hub writes and a promotion runbook.

P2 and P3 can run beside P4 once P1 is done.

## 11. Migration

Strangler, not big bang. Martin Fowler: "The alternative that my colleagues and I prefer, is to do a gradual process of modernization." Joel Spolsky: "When you throw away code and start from scratch, you are throwing away all that knowledge." So the core (hub, clock, deadlines, pain, runner) is new, built from scratch, and the old parts move onto it one at a time and are then removed. Replies and workers keep running the whole time. The request said "from scratch"; this is where the plan differs, and why. The cost: until P6, the old system and the trial (shadow) runs of the new one share the same 2462 MB and the same usage quota. So shadow runs use a no-write mode (the fake gh from the tests, no board or merge writes), take a limiter slot, and only one role is shadowed at a time. Question 5 asks.

## 12. Keep

- tools/secretary (say, done, relay, the claim gate): becomes ingest and the reply tools.
- route-merge-green-prs: becomes the merger.
- tools/board: becomes the sync writer.
- keep-output, for evidence.
- Worker accounts, gsu and sudo plans.
- The wiki, lessons, decision records and RCAs.
- CI workflows, the leak scan, protected paths.
- The comms app.

## 13. Retire

- Duplicate alarms that pain replaces (P3).
- The idle flag and the wake timer (P5, when replies move).
- The router and task-line files (P5 and P6).
- The manager session and its Stop-hook loop (P6).
- Most of the 54 timers (P6).

## 14. Process (R12)

- Done means Rule 9: a live end-to-end test passes and the metric holds for 3 days.
- A scenario that reproduces a bug comes before its fix.
- Subtract: each phase lists what it retires, and it is not done until those parts are gone.
- A rule written twice in lessons becomes a hook row or a test.
- Plans: this master plan, then one reviewed sub-plan per phase, then cards. Other agents help write them (R13): a planner run drafts, a fresh reviewer run looks for gaps, and the findings are applied before the user sees the plan. This plan was made that way: subagents drafted parts of it, and a fresh one reviewed it (15 findings).
- The hub, clock, hooks and merger get tier S review plus scenarios.
- A weekly pain review: top fingerprints, open cases, RCA cards.
- Every plan, card and promise has a deadline.

## 15. Risks

- The rebuild stalls while the old system rots. Mitigation: P0 ships the two fixes, and replies move first.
- Second-system effect (too much at once). Mitigation: small phases, exit tests, the subtract rule.
- The hub becomes the new single point of failure. Mitigation: restart, backups, deadman, a restore drill in P7, failover in P8, break-glass tools.
- `claude -p` behaves differently from the docs. Mitigation: the P0 spike comes before P1.
- Usage limits: more runs cost more. Mitigation: the context diet (about 21k base per run, 6.5), a budget per run, pain when a run is refused while quota is left.
- RAM: 2462 MB, and runs grow after they start (RCA 0031). Mitigation: a memory scope per run, a protected hub, clock and watchdog (6.12), P0 measurements, limiter.
- Security: the hub's system user and tokens, and a GitHub token on the VPS. Mitigation: least privilege, approvals, a global rule 6 review.
- Two writers during the move. Mitigation: board writes stay with the old tools until P6.

## 16. Open checks

Not verified yet:

- Which hooks fire under `claude -p` (docs summary only): P0 spike.
- Whether a hook can trigger the 70k handoff under `claude -p`, and whether the per-run memory scope works for worker accounts: P0 spike.
- Which run cap works under our login: `--max-turns` is not in `claude --help` of 2.1.332, and `--max-budget-usd` is untested: P0 spike.
- How late GitHub scheduled workflows run, if one becomes the third watcher: P7 sub-plan.
- systemd start limits and `OnFailure=` details for oneshot timers: P2 sub-plan.
- Whether GitHub's merge queue works for this repo: P5 sub-plan.
- Reddit: thread titles only; the comments were not read.

## 17. Questions for the user

1. Does this match your vision? Anything missing or wrong?
2. Ship the two #1420 P0 fixes (wake path, OK-review tool) on the old system now, and freeze only the cards that touch parts being rebuilt or retired? (yes recommended)
3. Later approvals: a system user for the hub (gsu, P1) and a GitHub token on VPS A for the deadman (secret, P2). OK to plan with these?
4. systemd timers instead of the cron you named? Cron would lose catch-up after downtime, `OnFailure=` pain and per-job memory limits (section 8). (yes recommended)
5. A gradual switch-over instead of from scratch? The cost: old and new share 2462 MB and the usage quota until P6, and shadow runs cannot write (section 11). (yes recommended)

## Sources

Official docs:

- Claude Code headless mode: https://code.claude.com/docs/en/headless
- Claude Code hooks: https://code.claude.com/docs/en/hooks
- Claude Code memory: https://code.claude.com/docs/en/memory
- Agent SDK sessions: https://code.claude.com/docs/en/agent-sdk/sessions
- k3s requirements: https://docs.k3s.io/installation/requirements
- k3s resource profiling: https://docs.k3s.io/reference/resource-profiling
- Kubernetes leases: https://kubernetes.io/docs/concepts/architecture/leases/
- Kubernetes jobs: https://kubernetes.io/docs/concepts/workloads/controllers/job/
- SQLite, when to use: https://www.sqlite.org/whentouse.html
- SQLite WAL: https://www.sqlite.org/wal.html
- Temporal activity timeouts: https://docs.temporal.io/encyclopedia/detecting-activity-failures
- Celery time limits: https://docs.celeryq.dev/en/stable/userguide/workers.html#time-limits
- healthchecks: https://healthchecks.io/docs/
- Alertmanager: https://prometheus.io/docs/alerting/latest/alertmanager/
- Google SRE, monitoring: https://sre.google/sre-book/monitoring-distributed-systems/
- systemd.timer: https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html
- systemd.service: https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html
- systemd-run: https://www.freedesktop.org/software/systemd/man/latest/systemd-run.html
- systemd resource control (MemoryMax): https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html
- loginctl (linger): https://www.freedesktop.org/software/systemd/man/latest/loginctl.html

Practitioner writing (opinion):

- Martin Fowler, Strangler Fig: https://martinfowler.com/bliki/StranglerFigApplication.html
- Joel Spolsky, Things you should never do: https://www.joelonsoftware.com/2000/04/06/things-you-should-never-do-part-i/
- Nomad instead of Kubernetes: https://falcao.org/posts/nomad-what-if-you-dont-need-kubernetes/
- Preprints on agents and time (not peer reviewed): https://arxiv.org/pdf/2510.23853 and https://arxiv.org/html/2601.13206v1

Community (Reddit, titles only, comments not read):

- https://reddit.com/r/ClaudeAI/comments/1yobmvr/
- https://www.reddit.com/r/devops/comments/1xyw515/
- https://www.reddit.com/r/github/comments/1yj54an/
- https://www.reddit.com/r/github/comments/1stvrn7/

Existing projects checked (none fits as is; gh api, 2026-12-20):

- https://github.com/gastownhall/gastown (MIT, multi-agent workspace manager)
- https://github.com/gastownhall/beads (MIT, git-backed task tracker for agents)
- https://github.com/BloopAI/vibe-kanban (Apache-2.0)
- https://github.com/anthropics/claude-code-action
- context-reset, the user's earlier project on GitHub (two-layer handoff; SESSION_STATE capped at about 8k tokens; read with gh api, 2026-12-20): adapted in 6.5, after a global rule 6 review
