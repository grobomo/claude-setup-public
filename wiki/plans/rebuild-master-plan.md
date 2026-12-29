# Plan: rebuild master plan (#1728)
<!-- Index: Rebuild master plan (#1728) || Root causes, hub, clock, deadlines, pain, claude -p runner, continuity, phases -->

Status: accepted, 2026-12-20. The user answered the walkthrough on #1728: points on question 1 at 20:41 and 20:44 CST (now R17-R21), then "Ok sounds good to all" at 21:27 CST, which accepts questions 2-5 as recommended (section 17), and at 21:44 CST asked me to resume the workers once they have tasks (R22). R23 is the user's card #1730 (phone alerts, decision [0150](../decisions/0150-web-push-for-deadline-events.md)). Phase 0 starts under the user's P0 on #1728. This plan supersedes [pipeline-rebuild-1420.md](pipeline-rebuild-1420.md); the tools it built stay in use until a phase below retires them. Decision record: [0149](../decisions/0149-rebuild-master-plan-accepted.md). Two fresh-subagent reviews: the first draft (15 findings, all applied) and this revision (20 findings, all applied; one fact in them did not hold, see R22).

## Summary

In short:

- The problem: one fact lives in many places with many writers; parts talk through files, flags and comment wording; one long manager session holds all authority; alarms have no owner; nothing tracks time; fixes ship without a whole-path test (RC1-RC10, section 3).
- The design: one hub (a small API over one database) owns every fact. A clock rings every 15 min and checks deadlines. Every task and promise has a deadline at 2x its estimate. When something feels wrong, a pain signal opens a case with an owner and a fix-it script (a runbook). Each task is one short `claude -p` run, briefed from the hub journal and the last handoff notes, so the runs feel like one session. Hooks follow a per-role policy, and watchers sit out of reach of what they watch. When a check stays failed, the watchdog starts a repair run on its own, and a session the user starts by hand loads the same state (6.7, 6.13).
- The build: the old parts are replaced one at a time while they keep running (the strangler approach), in Phases 0-7 (Phase 8 later). Five workers build parts side by side, so it is about 20 days of work; deadlines are 2x the estimate, the last one 2027-01-29 (section 10).
- The limit: the main host stays a single point of failure for now; the target is the hub back within 60 min of the alert (section 9).
- Agreed by the user on 2026-12-20 (21:27 CST). Phase 0 starts under the user's P0 on #1728.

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

From the user's comments on #1728 (2026-12-20, CST):

- R17: "I like the idea that there is no long running manager, and that any worker can take questions. But what happens when the system breaks? Currently I ssh to the server and attach the tmux panel then submit a prompt to the manager claude session. Without a long running manager session, what would happen when I manually start a claude code session? Would it pick up the correct context?" (20:41; 6.7, 6.13)
- R18: "Can we have a cron job that does a health check to make sure everything is running, and starts a claude session to troubleshoot it if not? Basically automating what I described above to save me the trouble of ssh-ing in." (20:41; 6.7, a systemd timer per question 4)
- R19: "Also, let's try to speed up the development rate. Today it was just you working, hopefully with 5 workers helping you can delegate tasks better and get done more quickly." (20:41; section 10)
- R20: "Try to think about which parts of the current system are functional enough to help you build the new one efficiently" (20:41; section 10)
- R21: "I started a new P0 for this card but all workers were working on other cards. Once you have the plan finalized assign workers to help you build each component" (20:44; section 10)
- R22: "I stopped all the workers, please resume them when you have tasks for them" (21:44; Phase 0). It reports the one stop, at 18:27 (failure 4): every worker's stop marker is dated 18:27, so no worker was stopped again.

The answer to the walkthrough, 21:27: "Ok sounds good to all" (section 17).

From #1730, the user's card (2026-12-20):

- R23: "I added claude todo to home screen, can you enable badge notifications to alert me only when a deadline has arrived? Or if you finish early" and "No badges for anything else right now, only when a manager deadline has arrived or the manager's task for that deadline is ready early" (6.3)

## 2. What went wrong

Counts from this repo and host, 2026-12-20 (evidence: kept-output/20261220-132431-sxKXv3.txt in the state dir):

- 1072 lessons, 146 decision records, 31 RCAs, 183 tools, 70 module dirs, 54 user timers, 47 files that start `claude -p`. RCA 0032 followed at 17:35, so 32 RCAs now.
- 299 commits since 2026-12-18, 36 of them about alarms, alerts or watches.
- Lessons by topic (file names): tests and fixtures 110; hooks, gates, denies and guards 73; merges, batches and rebases 33; CI and flakes 32; twin cards, columns and labels 27; idle, starved, wake and standby 22; alarms and watchdogs 21; sudo and gsu 19; secretary and replies 13.

Four failures today show the pattern (times CST).

1. The manager sat idle for 7 hours. Its turn ended at 05:18:23 and the Stop hook set the idle flag. 8 seconds later a headless `claude -p` claim check ran a prompt hook that deletes the idle flag on every prompt, its own or not. Without the flag the wake timer exits without a log line. 1376 `claude -p` runs happened from 05:00 to 12:59, so the flag never lasted. The user's Wake tap at 12:35 hit the same silent exit. Four protected PRs waited 5 to 7 hours, and the merge sweep refused them 871 times (all on 2026-12-20, up to 12:44). Evidence: kept-output/20261220-124123-HaM4d9.txt, 20261220-124108-Rd4f9O.txt, 20261220-124108-97wTWE.txt, 20261220-124215-3PoyvX.txt, 20261220-143812-0HubRJ.txt.
2. OK reviews were blocked. At 07:29 a merged card (B10, PR #1497) added `pr review` to the raw gh deny hook, but no tool posts an OK review yet, and tier S PRs merge only on that review. Evidence: kept-output/20261220-124755-QFBdb2.txt.
3. The board showed the wrong card in Now. A timer (#545) guesses the manager's task line every 5 min with one Haiku call on the last 40 entries of its newest transcript. Today it set the line to #1420 four times (13:20, 14:10, 14:40 and 14:55); the 13:20 and 14:10 lines name plan work for #1728. The board puts exactly the cards named by fresh task lines in Now, so #1420 showed there, and the user asked why. The state was guessed from activity, not declared (RC1, RC2). Evidence: kept-output/20261220-150932-fsuNQI.txt, 20261220-155520-cmkpDd.txt.
4. The user's P0 for this plan did not start. The user set P0 on #1728 at 16:16:51. The card carries the manager label, so no worker may take it, and no card labelled p0-of-1728 existed. In that case the router routes as normal and only logs "P0 #N waits for a startable card" (tools/route-cards-to-workers, docstring lines 134-142): 124 such lines by 21:06. The router's auto-split, which files P0 sub-cards, never runs while a P0 is pending. Its one alert (item 4681 at 16:19, "P0 #1728 needs a plan + startable cards") was deferred by me, since the plan was not agreed yet, and no deadline noticed the wait. The workers stayed on other cards until the user stopped all 5 at 18:27 (18:27:02 to 18:27:41). Evidence: kept-output/20261220-210658-y4dMb7.txt line 9 (the 124 lines); 20261220-214101-eVyx9Y.txt lines 3-7 (stop times) and 44-45 (split items, item 4681).

The first two came from fixes that were right on their own. Nothing tested the whole path: an idle manager plus headless runs, or a review step plus the new deny rule. The third shows state guessed instead of declared. The fourth shows work waiting on one session, with no deadline to notice the wait.

The old plan has 17 steps: 13 "built", 3 "built, part", 1 "built, move not confirmed". Its 4 h acceptance run has not passed, and the user still sees idle workers and silent failures. Built is not the same as working.

## 3. Root causes

Each root cause: what it is, the evidence, and what the new design does about it. RCA numbers point to [wiki/rca/](../rca/README.md).

- RC1, no single owner of state. The same fact lives in many places (board columns, labels, task-line files, flag files, the secretary DB, status files), and several writers change each one. Evidence: RCA 0014 ("Now" had four writers), 0022, 0006, 0007, 0003. Design: one store, the hub, owns each fact, with one writer per field. The board becomes a projection of the hub.
- RC2, coordination by side effects and text conventions. Parts talk through files, flags, comment wording and labels, not typed messages. A missing or reworded line breaks a reader without a sound. Evidence: RCA 0011, 0016, 0017, 0020, 0025, and today's idle flag. Design: typed objects and events in the hub API. Unknown or malformed input is rejected loudly.
- RC3, hooks are global and blind to the caller. A hook written for the manager runs for every `claude -p` run too. Evidence: today's idle flag: mark-board-working.sh, a UserPromptSubmit hook (install-continuous-work.sh line 87), deletes the idle flag (line 11) and keeps every prompt, headless or not, in user-messages.txt for the Stop judge (the last 5, line 28), with no role check; RCA 0009, 0026. Design: every run carries a role, and one hook dispatcher applies a per-role policy table that has fixture tests. The managed firewall hook (decision 0144) is not part of the role table: it stays in managed settings, root-owned, the same for every role, so no role entry can turn it off (6.14, decision 0174).
- RC4, authority and continuity sit in one long-running manager session. When it sleeps or loses context, reviews, replies and merges stop. Evidence: today's 7 h idle; today's P0 for this plan, which waited more than 5 h for the manager to split it (failure 4); on 2026-12-19 the manager ran 156 hand-merges and 167 approve-pr calls (old plan data). Design: no manager session. Its jobs become tasks that any runner can take, and continuity lives in the hub journal.
- RC5, detection without response. Alarms fire, but nobody owns them and nothing checks that they cleared. Evidence: the major digest alarm is about 28 h old tonight (SESSION FACTS, 22:21 CST), after the claim gate refused its post twice, and 6 of 27 QA notes were refused in one run (nobody owns either refusal); the daily reflection died at 05:05 on two refusals (the claim gate at 05:01, then the twin check of `board add`; kept-output/20261220-221130-aCYW2M.txt); the router filed 27 identical "split found nothing" items for #1420 from 07:32 to 12:57 CST (split_empty, tools/route-cards-to-workers line 3369, no dedupe; kept-output/20261220-214101-eVyx9Y.txt line 44); RCA 0026, 0027, 0028, 0030; 36 alarm commits in 2 days. Design: every pain signal opens a case with an owner, a deadline, a runbook and an escalation path.
- RC6, no sense of time. Tasks have no deadlines, and nothing notices a task that has not started or is late. Evidence: RCA 0029 (a PR open 9.6 h against a 4 h limit), 0030, and today's 5-7 h PR waits. Design: the clock, a deadline on every task and promise, reminders, and pain when late.
- RC7, no end-to-end tests of real paths, limits and environments. Unit tests pass on tiny data; real paths fail on size, environment or timing. Assumptions about tools are not verified, and fixes ship through the pipe they repair. Evidence: RCA 0001, 0002, 0004, 0008, 0012, 0013, 0015, 0018. Design: scenario tests in containers with a fake clock, fake gh and fake claude. Each RCA becomes a scenario, and canary probes run on the live system.
- RC8, no capacity model. Runs start without checking RAM, usage limits or GitHub rate limits. Evidence: RCA 0031 (gh shims ran out of memory, down 70 min), 0021, 0010, 0018; the host has 2462 MB RAM and 2 CPUs. Design: a limiter admits work only when capacity exists.
- RC9, complexity by accretion, and rules kept as prose. Each problem added a tool, a timer, a hook or a lesson, and little was removed. Prose rules are followed differently from run to run. Evidence: 183 tools, 54 timers, 1072 lessons, 73 lessons about hooks and guards; RCA 0005, 0022. Design: subtract while building. A rule that matters becomes a hook row or a test, not a lesson.
- RC10, done means merged, not working. A step counts as done when its PR merges, not when the live system meets its target. Decisions were not checked against goals (RCA 0021: a 90% weekly usage cap shipped, and "Nobody asked the user whether a reserve was wanted"). Evidence: the old plan's 17 steps are built but acceptance has not passed. Also today: the #1420 P0 grew to 203 sub-cards, 189 of them in Verify (built, not yet confirmed working), 14 Queued and 0 runnable (kept-output/20261220-202324-nHYVyP.txt). Design: done means a live end-to-end test passes and the metric holds for 3 days.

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
- 0032 worker PR open 28 h (stale stat after a rebase): RC2, RC6, RC7. Merger reads the diff from the PR, not the body text; verdicts bound to the head sha; a new head makes a reviewer task with a deadline, and conflict fix runs are tasks with deadlines (its fix run waited about 6 h).

## 5. Rules of the design

Named Rule 1-11 so they do not clash with Phases 0-8. "P0" alone means the top priority the user can set on a card, never a phase. "Global rule N" means the user's standing rules.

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

Access: local parts use the Unix socket with a token per agent. Remote workers reach it over an SSH-forwarded socket (mTLS only if the Phase 1 sub-plan finds a need). The hub runs as its own system user (needs a gsu approval).

Resilience: systemd restarts it (`Restart=always`, `StartLimitIntervalSec=0`, a negative `OOMScoreAdjust=`; 6.12), with a watchdog ping; a backup each tick (SQLite online backup) goes to the VPS; Phase 7 adds a restore drill on the VPS, and failover waits for a later phase (section 9). The hub expires stale leases on every call, not only at ticks.

### 6.2 Clock (R4)

A bell every 15 minutes: a root-owned systemd timer with `OnCalendar=*:0/15`, `Persistent=true` (a bell missed while the host was down rings at boot) and `AccuracySec=1s` (the default is 1 min). Each tick:

1. writes a tick event;
2. scans start-by times, heartbeats, due times and leases;
3. sends reminders and raises pain;
4. pings the deadman (6.7), but only when the hub answered, so a long hub outage reaches the deadman too;
5. writes a local mirror with its write time: open cases, running tasks and their leases, the newest journal entries and handoffs, and waiting user items (read by 6.7 and 6.13 when the hub is down).

How runs feel it: every brief starts with a time banner (now, the task's deadline, time left, open promises, and how long the oldest user item has waited). During a run, a PostToolUse hook adds one short line when a new bell has rung or a new message has come in, for example "Bell 14:15. Task due 14:30, 15 min left. 1 new user reply." This is how a run feels time pressure.

### 6.3 Deadlines and reminders (R5)

Every task gets four limits, borrowed from Temporal's activity timeouts: start by, heartbeat interval, due at, and a hard stop (the runner kills the run with `timeout`). Plus an attempt limit.

Defaults, my choice (the user may change them): a reply to the user starts within 10 min and is done within 30 min; a review within 60 min; a build card within 4 h.

Reminders: at 50%, 80% and 100% of the time the clock sends a message to the task. A running task sees it at once, on the PostToolUse hook line; a task that is not running sees it at the top of its next brief. At 100% the clock also raises pain, and at 2x the user hears about it.

Promises: when a reply says "Deadline: X by HH:MM", ingest records a promise with that time, and the clock checks it like any task.

Done is checked by code, not taken from the run: the PR merged, the reply posted, the test passed. So a deadline cannot reward a shortcut.

Phone alerts (R23, #1730, built in Phase 0): Web Push to the comms app on the user's Home Screen. Only two events send one: a manager deadline arrived, or the task for that deadline is ready early. No reminder, pain signal, deadman alert or usage notice sends a push or sets the badge. The app badge shows the count, and opening the app clears it. iOS allows this only for a web app added to the Home Screen, from iOS 16.4, and only after the user taps a button in the app and allows notifications (WebKit). Until the hub exists (Phase 1), deadlines live in a small local store, `tools/deadline`, in the state dir. Until ingest records promises (Phase 4), the manager records each date it posts with `tools/deadline add` and marks the task ready with `tools/deadline done`. Phase 2 moves the store into the hub. Decision [0150](../decisions/0150-web-push-for-deadline-events.md): push for deadline events only; decision 0111 (TOTP typed at the gsu terminal, no push yet) stays.

### 6.4 Pain (R6)

A pain signal has a source, a kind, a severity, a subject, evidence and a fingerprint (to merge repeats).

Master log (#2882): every part also writes noteworthy events to one local master log, with a filter per part (rules plus a learned baseline) that sets the level: drop, log, pain, or a P card through the responder. Sub-plan: [master-log.md](master-log.md).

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

1. Merge repeats by fingerprint. Grouping and inhibition (Alertmanager's ideas) wait for the Phase 3 sub-plan, if the counts show a need.
2. Open a case with an owner and a deadline.
3. Run the runbook for that kind, then check that the sensor clears.
4. If it does not, start a `claude -p` diagnosis run (30 min deadline).
5. If the case is still open, tell the user, at most 3 times a day (my default; Google SRE: "Every page should be actionable").
6. The same fingerprint 3 times in 7 days opens an RCA card.

The clock checks the responder's own heartbeat each tick. A stale one goes to the watchdog (6.7), which restarts it; if it stays stale, the user hears, because the responder cannot handle its own case. If the hub is down, the responder cannot run; the watchdog's repair run (6.7) covers that case.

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

Base cost per run, the context diet (measured 2026-12-20, about 18:20 CST): a fresh session started at about 45k tokens (44,991 on the first turn in this repo); with unused tools, skills and plugins off it is 17.8k, about 21k with the SessionStart facts. Evidence: kept-output/20261220-181257-Y28TdM.txt. Workers get the same settings through the Phase 4 sub-plan.

Roles that use an LLM: secretary (replies), receptionist (live chat, read-only, Haiku; decision 0173), reviewer, builder, planner, diagnosis, repair (6.7), reporter, and operator (a session the user starts by hand, 6.13). Plain code: merger, sync, clock, dispatcher, and responder steps 1-3. The manager's jobs (reply, review, plan, decide) become task types; decisions still get decision records.

Slots: each slot runs as a worker account (the Phase 4 sub-plan maps them). About 3 slots on this host, measured in Phase 0; VPS slots register with the hub.

### 6.6 Hooks (R10)

One hook dispatcher reads CLAUDE_ROLE and looks up a policy table: role, event and tool pattern map to allow, deny, add context, or count. The table is data in a local file, with fixture tests, and the hook path never calls the hub, so a hub outage cannot block every tool call, including the repair. A run with no CLAUDE_ROLE is a session started by hand and gets the operator policy (6.13); a role that is set but not in the table gets a safe default. Deny hooks set `onFailure: "block"`, so a crashed hook cannot let a call through. A CLI without `onFailure` would let calls through instead, so the runner checks a pinned minimum CLI version, a scenario test runs a crashing hook, and no run passes `--bare` (it skips hooks). Hooks are also sensors: deny hits and hook errors go to a local pain spool first, and the hub reads it. No idle flags at all: the runner knows what runs. Today's task-line hook splits commands on `|`, `;`, `&&`, `||` and newlines (modules/claude/continuous-work/require-task-line.py line 52) after `shell_text` blanks quoted text (line 133), so a `|` inside quotes starts no segment (tested 2026-12-20: `tools/doing "#1 x | rm y"` gives one segment). The dispatcher reuses that code and its tests.

### 6.7 Watchdog and deadman (R8)

Watchdog: a root timer every 5 min checks hub health, the last tick (under 25 min old: one missed tick plus 10 min), the responder, slots, disk and RAM. It restarts the hub and the responder. If the hub is down, it writes pain to a local spool that the hub reads on restart.

Repair run (R18): when the same check fails on 2 watchdog runs in a row, the watchdog starts a repair run on its own. This automates what the user does today (ssh in, attach tmux, prompt the manager). It is a root-owned system unit that runs `claude -p` as the account that runs Claude, with CLAUDE_ROLE=repair, and it does not need the hub: its brief comes from local files (the failed checks, the pain spool and the clock's local mirror, 6.2), plus systemctl and journalctl output. Limits: a lock (one at a time), at most 4 a day, a 30 min deadline, and its own memory scope (6.5). Its handoff goes to the spool, and the hub reads it into the journal on restart. It acts with that account's rights only, from a fixed allow-list (a flat local file until the Phase 4 dispatcher): read status and logs, restart user units, change files the account owns. It gets no sudo and no gsu run, since gsu needs the user's code; a fix that needs root goes to the approval queue, and the user is alerted. The watchdog runs as root, so it does not open files the account can write: it passes their paths, and the run reads them itself. Log, spool and mirror text in the brief is marked as untrusted data (it can hold GitHub comment text), and the hub reads the run's handoff as data, not as instructions. If the repair run fails or hits its cap, the watchdog sends the deadman a fail ping, and the deadman alerts the user on both channels.

Deadman: off the box, on VPS A. The clock pings it each tick; no ping for 35 min (two missed ticks) means it alerts the user on GitHub and on a second channel that does not need GitHub (the Phase 2 sub-plan picks it). First a small script, maybe healthchecks later (after a global rule 6 review). It needs a GitHub token on the VPS (an approval). The main host also watches the VPS, so each watches the other.

### 6.8 Ingest and replies

The secretary's collect step becomes the ingest controller: each new user comment, reaction or app tap becomes a message plus a reply task (due in 30 min). The claim gate stays. A Wake tap becomes an event that starts a dispatch at once. Replies still go out only through the secretary tools. Claim gate findings from this plan's posts (tools/check-claims): it loads only some evidence kinds (a kept-output path, a repo path:line, OWNER/REPO#N, a sha, or a URL on its host list; lines 60 and 246-247), it checks each claim alone, and it caches only "yes" verdicts. It refuses automated writers too: the major digest twice, 6 of 27 QA notes in one run, and the daily reflection (RC5). In the new design a refusal is a pain signal with an owner, and automated writers quote kept output. Phase 4 builds this.

### 6.9 Merger

One merger, plain code (today's route-merge-green-prs). It reads verdicts from the hub, each bound to the PR head sha. The OK review becomes a reviewer task due in 60 min, not a manager step.

### 6.10 Sync and status

Sync is the only writer of board columns and labels: it projects hub state onto the board (Phase 6). One status page in the comms app, built from the hub: tasks, deadlines, cases, slots. Timers fold from 54 to about 10.

### 6.11 Tests

Scenario tests in podman containers with a fake claude, fake gh and a fake clock. Phase 1b builds this harness. Each phase adds the scenarios for the RCAs it touches (each fails on the old design and passes on the new one), so all 32 are covered by Phase 6, not written up front. Canary probes on a private test issue: post a comment, expect a reply before its deadline. Shadow mode before each cutover: the new part runs beside the old one and the results are compared. A break-glass path (the old manual tools) stays until Phase 6.

### 6.12 Limiter

Admits a run when a slot is free, free RAM is above a floor, and the GitHub rate limit has room. Replies to the user go first. Podman scenario tests take a slot too. Its numbers come from the Phase 0 measurements.

A RAM check at the start cannot stop out-of-memory kills, because runs keep growing (RCA 0031). So each run gets its own `MemoryMax=` and `TasksMax=` scope (6.5). The hub, clock and watchdog get a negative `OOMScoreAdjust=` and `Restart=always` with `StartLimitIntervalSec=0`, because `Restart=on-failure` treats earlyoom's SIGTERM as a clean exit (RCA 0031).

No usage gate and no reserve (decision 0072) unless the user asks for one. When a run fails on the usage limit, ready tasks wait for the reset, and the user gets one plain notice: "Out of usage until HH:MM".

Missing data (RCA 0020: an empty usage value crashed the router):

- no free slot or lease: blocks (fail-closed);
- RAM reading missing: runs go, the scope still caps them (fail-open, plus pain);
- GitHub rate data missing: runs go, writes retry from the outbox (fail-open, plus pain);
- usage reset time missing: the notice says "reset time unknown" (fail-open).

A run refused while usage quota is left raises pain.

### 6.13 A session the user starts by hand (R17)

When the user ssh-es in and runs `claude`, a SessionStart hook prints what a headless run's brief holds: the time banner, open cases, running tasks and their leases, the newest journal entries and handoffs, and waiting user items. It reads the hub, or the clock's local mirror (6.2) when the hub is down, and says which one it used and how old the mirror is. So the session starts from the system's state, not from one old session. The runner sets CLAUDE_ROLE for every run, so a session without it is a manual one, with role operator (6.5, 6.6): it sets no idle flag, has no Stop-hook loop, and gets the same context diet as runs (6.5). Today's SESSION FACTS hook already prints a version of this; Phase 4 points it at the hub.

### 6.14 Agent firewall

The user asked (#2092) whether the rebuild changes the agent firewall (decision 0033). Decision 0174:
1. The agent firewall stays, unchanged in what it scans (modules/agent-firewall/).
2. In the hub, the ingest step (6.8) wraps every outside text (GitHub comments, chats, web pages, files from other agents) with agent_firewall.wrap once, before any role reads it. Callers stop wrapping by hand (today the comms app does it, modules/comms-app/serve-comms-app.py).
3. The managed firewall hook (decision 0144) stays outside the per-role dispatcher (6.6): managed settings, root-owned, the same for every role.

### 6.15 Self-reliant operations

The office keeps itself alive without the user: one owner per duty (detect, restart, escalate) for every running part. The 8 phases are in wiki/plans/self-reliant-ops.md (#3881, part of #1728).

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
 [watchdog root] -> repair run
 [deadman on VPS]
```

Flow A, a user comment:

1. Ingest sees it and writes a message plus a reply task (start by +10 min, due +30 min).
2. The dispatcher claims a slot; the runner starts `claude -p` with role secretary.
3. The run reads the thread, replies through the secretary tool, and returns a handoff.
4. Not started in 10 min: the clock raises pain, and the responder checks the limiter and slots. Past due: the user hears why.

A chat hand-off follows the same path (decision 0173): the receptionist answers at once, and when the chat needs work it writes a hub message, which makes a secretary task with a due time from its priority. Nothing waits on a manager session.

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

Flow F, a check stays failed (R18):

1. The watchdog finds the same check failed on 2 runs in a row (10 min).
2. It starts one repair run, briefed from local files (6.7).
3. The run fixes the cause or writes what it found; its handoff goes to the spool.
4. The run failed, or the daily cap is hit: the deadman alerts the user.

## 8. System vs user timers (R7)

- System units (unit files root-owned; Claude cannot change them without a gsu run): clock, watchdog, hub service. The hub and clock run as the hub's own user; only the watchdog runs as root, because it restarts the hub. These are the watchers, kept out of reach of what they watch (Rule 7). The repair run (6.7) is a system unit too, started by the watchdog; it runs as the account that runs Claude.
- User units (Claude may tune them): dispatcher, reports, cleanups.

Why systemd timers rather than cron: both are installed (cronie 1.7.0 and systemd 257). systemd gives catch-up after downtime (`Persistent=`), logs in the journal, `OnFailure=` for pain, and the same root and user split (system units, and user units kept running by linger). We already run 54 user timers, so nothing new gets installed. The request said cron. Cron would cost three things: no catch-up for runs missed while the host was down, no `OnFailure=` (a failed job raises no pain), and no per-job memory limit. Question 4 asks.

## 9. No single point of failure (R8)

Honest limit: the main host stays a single point of failure, in this plan and after Phase 7, so R8 is not fully met yet. Recovery-time target: the deadman alerts within 35 min of the last tick, and the hub runs again on the VPS from the last tick's backup within 60 min of the alert, losing at most 15 min of data (one tick). Phase 7 delivers that alert and a tested restore drill, not automatic failover: a standby that takes over without a fence could become a second writer. Real failover (an epoch fence on every hub write plus a promotion runbook) is a later phase, Phase 8, planned only after Phase 7's drill works.

- Hub crash: systemd restart, watchdog, a backup each tick; restore on the VPS in Phase 7.
- A check stays failed: the repair run (6.7), then the deadman.
- Clock stops: `Persistent=` catch-up, watchdog, deadman.
- A run dies: its lease expires and the task runs again.
- Out of memory: each run in its own memory scope; the hub, clock and watchdog protected (6.12).
- Merger dies: it is stateless and idempotent; the next run picks up.
- GitHub down: outbox and retries; the deadman's second channel.
- Usage limits: no reserve (decision 0072); tasks wait for the reset, and the user gets one notice.
- The manager session: gone. A session the user starts by hand loads the system's state (6.13).

If both hosts are down at once, nobody alerts. Decision 0207 (wiki/decisions/0207-pod-watch-no-hosted-service.md) answers it with no hosted service: nodes watch each other (plan wiki/plans/watch-group.md); a third node closes the gap.

## Phases (section 10)

Each phase starts with its own reviewed sub-plan. Durations are targets and get revised after Phase 0. The freeze holds only cards that touch a part being rebuilt or retired; all other cards keep running. Its cost: the held cards wait about 3 weeks; Phase 0 lists them on #1728.

Build with what works today (R20): the board, the router and its 5 workers, CI, the merge sweep, the secretary and its claim gate, keep-output, and the SESSION FACTS hook. Two parts stall that pipeline, so Phase 0 fixes them first: the wake path (failure 1) and an allowed path for the tier S OK review (failure 2; the manager may not run approve-pr, #1597).

Speed (R19, R21): the parts are cut along the hub's API seams, with one owner card per part, so up to 5 workers build side by side. Workers also draft the Phase 1-4 sub-plans, and I review them; each sub-plan ends with its card list (title, files, done when). Workers cannot write the board themselves ([p0-all-hands.md](p0-all-hands.md)). The router's auto-split never runs while a P0 is pending, and it reads only the newest "Plan:" comment on #1728 (tools/route-cards-to-workers, docstring lines 112-142). So I file the Phase 0 cards by hand (failure 4). Nothing backs off a split run that makes no cards: the router runs each minute (modules/claude/continuous-work/claude-route-now.timer line 7), and a new split run starts a tick after the last one ends, each empty one with its own "split found nothing" item (`split_start` and `split_empty`, tools/route-cards-to-workers lines 3462-3530 and 3369-3395). So the auto-split stays off (ROUTE_P0_SPLIT=off) until a Phase 0 card, the split backoff, makes a split that made no cards wait for a new "Plan:" comment. When a sub-plan is accepted, I post a new combined "Plan:" comment with the card lists of all accepted sub-plans and turn the auto-split on; it files them (at most 6 cards an hour; duplicate titles are dropped). If it has not filed a list within 2 h, I file the rest by hand. The router ends P0 mode once every p0-of-1728 card is in Verify or Done (#597), so the next phase's cards are Queued before the last card of a phase reaches Verify.

Pipeline speed (gh, 2026-12-20 18:28 CST; evidence kept-output/20261220-182818-gaVvJU.txt): 107, 163 and 112 PRs merged on 12-18, 12-19 and 12-20 (the last day up to 18:28), a median of 43 min from open to merge (last 500 merges), and 13 open PRs. Merging is not the bottleneck; the soak days are. So Phase 5 moves the roles in pairs.

Target dates from 2026-12-20 (each day of delay moves them a day): Phase 0 12-21; Phase 1a 12-22; Phases 1b, 2, 3 and 4 side by side 12-23 to 12-27; Phase 5 12-28 to 01-07; Phase 7 beside Phase 5, by 12-31; Phase 6 01-08 to 01-09. That is about 20 days of work. Deadlines at 2x the time from 2026-12-20: Phase 0 12-22; Phases 1-4 01-03; Phase 7 01-11; Phase 5 01-25; Phase 6 (the last) 2027-01-29.

- Phase 0, fixes, spike and baseline (1 day). Cards: the wake path fix; the allowed path for the tier S OK review (PR 1540 is its first test); the split backoff (Speed, above); the phone alerts (#1730, 6.3); the spike and baseline; and one sub-plan draft each for Phases 1, 2, 3 and 4. Once the first cards are filed, I resume all 5 workers (R22). Mine: the freeze list, mapping the 14 Queued p0-of-1420 cards onto this plan (#1739), and the reviews. Measure RAM and CPU per `claude -p` run at 1 to 4 at once. Spike: which hooks fire under `-p`, the environment hooks see, whether a hook can trigger the 70k handoff (6.5), the per-run memory scope, `--json-schema`, which run cap works under our login (`--max-turns` is not in `--help`; `--max-budget-usd`), permission prompts, exit 143 on timeout, usage per run. Record today's metrics as the baseline. Exit: all 5 workers on Phase 0 cards (R22); the two fixes and the split backoff merged and working on the live system, and the auto-split on; the phone alerts built and tested with a fake push subscription (a deadline due in 2 min sends one push, a pain signal sends none); a spike report on #1728; and the four sub-plans reviewed, then updated after the spike report. The user's tap test on the phone (#1730) is not an exit, since it waits on the user: the push key pair is a new secret, and the firewall may need a gsu run.
- Phase 1a, the API contract, a stub server and a harness skeleton (1 day, two cards). The other parts code against the stub, so they need not wait for the real hub. The skeleton (a fake clock, fake gh and fake claude in podman) is what the Phase 2, 3 and 4 exit tests run on; Phase 1b grows it. Exit: the contract tests pass against the stub, and one scenario runs on the skeleton; only then do Phases 1b, 2, 3 and 4 start.
- Phases 1b, 2, 3 and 4, side by side (5 days; one card each for Phases 1b, 2 and 3, and three for Phase 4 that its sub-plan defines, so six cards on five workers; the last days join each part to the real hub):
  - Phase 1b, the hub, and the full scenario harness grown from the Phase 1a skeleton. Exit: the same contract tests pass against the real hub; the harness runs the first RCA scenarios; 1000 parallel claims give one winner each; kill -9 during writes, then `integrity_check` passes; a backup-restore drill works.
  - Phase 2, clock, deadlines, deadman, the local mirror and the repair run (6.2, 6.7). Until the Phase 4 dispatcher, the repair role's allow-list is a flat local file. Exit: fake-clock scenarios give one reminder per threshold and one pain signal each; 4 ticks an hour for 24 h; the mirror carries its write time and is rewritten each tick; a stopped clock brings a deadman alert within 35 min on both channels; a check that fails twice starts one repair run, and the daily cap holds; a second failure during a run starts no second one (the lock); a run past 30 min is stopped; a failed repair brings a deadman alert; with a seeded fault on the live system, one real repair run starts from the root unit, stays inside its allow-list and memory scope, and writes its handoff; the deadlines in `tools/deadline` move into the hub, and the Phase 0 push test still passes.
  - Phase 3, pain. Exit: each RCA scenario written so far opens one case with the right owner and runbook; a flood of 100 signals opens 1 case; the 3-a-day cap holds.
  - Phase 4, runner, journal, continuity layer, limiter, role hooks, ingest, the manual-session hook (6.13), the time banner and the bell hook (6.2). Exit: a task that needs 3 runs finishes through the journal and handoffs; kill -9 on a run leads to lease expiry on the next hub call, a retry, then a signal to a stand-in pain receiver (Phase 3 builds the real responder beside it); the hook policy tests pass in shadow mode; a session started by hand prints the brief, from the mirror when the hub is stopped; a run's brief starts with the time banner, and a bell during a run shows on its next tool call.
- Phase 5, move the roles over in pairs (11 days). Its first day also does a one-time import of the board into the hub (exit: the imported cards match the board). Pairs, in order: replies and reports; review and OK, and merges; builds and planning. Each pair: shadow, cut over, retire the old parts, then 3 clean days; the next pair's shadow runs during those 3 days. That is a day to shadow the first pair, then 3 days per pair (cut over and retire on the first of them), and a last day to measure the targets: 11 days. Targets: reply p95 under 30 min, OK to merged p95 under 60 min, workers busy 80% or more, no user item older than 60 min. Cards include: "hub ingest wraps outside text with agent_firewall.wrap; test: a chat with an injection line reaches the secretary task wrapped and flagged" (6.14).
  - Phase 5 card: "receptionist hand-off writes a hub message" (moves with the secretary pair, replies and reports). Today it calls `add-local`; after the move it posts a hub message that makes a secretary task. Exit: a chat hand-off shows as a task with a due time, and no manager session is needed.
- Phase 7, restore on the VPS (2 days, beside Phase 5). Exit: with the main host stopped, the VPS alerts within 35 min, and a restore drill brings the hub back on the VPS within 60 min of the alert.
- Phase 6, board as a projection; retire the old system (2 days). Retire the manager session, flag files, wake timer, router, task-line files and most timers. Exit: one writer per field (audited), about 10 timers, no long-running claude, all scenarios green.
- Phase 8, failover (later, its own plan after Phase 7's drill; not in the dates above): an epoch fence on hub writes and a promotion runbook.

## 11. Migration

Strangler, not big bang. Martin Fowler: "The alternative that my colleagues and I prefer, is to do a gradual process of modernization." Joel Spolsky: "When you throw away code and start from scratch, you are throwing away all that knowledge." So the core (hub, clock, deadlines, pain, runner) is new, built from scratch, and the old parts move onto it one at a time and are then removed. Replies and workers keep running the whole time. The request said "from scratch"; this is where the plan differs, and why. The cost: until Phase 6, the old system and the trial (shadow) runs of the new one share the same 2462 MB and the same usage quota. So shadow runs use a no-write mode (the fake gh from the tests, no board or merge writes), take a limiter slot, and at most one pair of roles is shadowed at a time; the limiter caps their RAM. Question 5 asked; the user agreed.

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

- Duplicate alarms that pain replaces (Phase 3).
- The idle flag and the wake timer (Phase 5, when replies move).
- The router and task-line files (Phases 5 and 6).
- The manager session and its Stop-hook loop (Phase 6).
- Most of the 54 timers (Phase 6).

## 14. Process (R12)

- Done means Rule 9: a live end-to-end test passes and the metric holds for 3 days.
- A scenario that reproduces a bug comes before its fix.
- Subtract: each phase lists what it retires, and it is not done until those parts are gone.
- A rule written twice in lessons becomes a hook row or a test.
- Plans: this master plan, then one reviewed sub-plan per phase, then cards. Other agents help write them (R13): a planner run drafts, a fresh reviewer run looks for gaps, and the findings are applied before the user sees the plan. This plan was made that way: subagents drafted parts of it, and fresh ones reviewed it twice (15 findings, then 20 findings). Workers draft the Phase 1-4 sub-plans and build each part (R21).
- The hub, clock, hooks and merger get tier S review plus scenarios.
- A weekly pain review: top fingerprints, open cases, RCA cards.
- Every plan, card and promise has a deadline.

## 15. Risks

- The rebuild stalls while the old system rots. Mitigation: Phase 0 ships the two #1420 fixes, and replies move first.
- Second-system effect (too much at once). Mitigation: small phases, exit tests, the subtract rule.
- Parallel lanes collide (two workers change the same file, or a part waits on one not built yet). Mitigation: the API contract and stub (Phase 1a), one owner card per part, sub-plans that name the files each card changes, and the auto-split skips a card whose Plan names a file an open PR changes.
- The hub becomes the new single point of failure. Mitigation: restart, backups, deadman, a restore drill in Phase 7, failover in Phase 8, break-glass tools.
- `claude -p` behaves differently from the docs. Mitigation: the Phase 0 spike comes before Phase 1.
- Usage limits: more runs cost more. Mitigation: the context diet (about 21k base per run, 6.5), a budget per run, pain when a run is refused while quota is left.
- RAM: 2462 MB, and runs grow after they start (RCA 0031). Mitigation: a memory scope per run, a protected hub, clock and watchdog (6.12), Phase 0 measurements, limiter.
- Security: the hub's system user and tokens, a GitHub token on the VPS, the push key pair for the phone alerts (a new secret), maybe a firewall rule for Apple's push service (a gsu run), and the repair run, which reads text that GitHub comments can reach (6.7). Mitigation: least privilege, approvals, a global rule 6 review; the repair run has no sudo, a fixed allow-list, and its inputs are marked as data.
- Two writers during the move. Mitigation: board writes stay with the old tools until Phase 6.

## 16. Open checks

Not verified yet:

- Checked, result: all five tested events (SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, Stop) fire under `claude -p` on 2.1.332, so a hook is not role-blind by itself and needs the role policy (RC3). Details: [claude-p-hooks-spike.md](../howto/claude-p-hooks-spike.md).
- Checked, result: yes. Under our login a PostToolUse hook read the context size from the transcript and stopped a `claude -p` run (exit 0, `terminal_reason` hook_stopped); a control run with an unreachable limit completed. Details: [claude-p-handoff-spike.md](../howto/claude-p-handoff-spike.md) (#2735). Live run, result: yes (#2760). The context grew 16k -> 38k -> 59k -> 80k and the model wrote a good handoff after the warning, before the stop. Caveat: one tool result can add 20k+, so the warning came at 80k, not 70k; the runner should warn near 60k (or cap tool output). Details: [claude-p-handoff-live-spike.md](../howto/claude-p-handoff-live-spike.md).
- Checked, result (2026-12-24, Claude Code 2.1.332, manager account logged in): the `autoMemoryDirectory` settings key gives each run its own memory scope (env-only: sees=yes files=2; settings-key: sees=no files=2). Worker accounts: unproven (not logged in). Details: [claude-p-memory-scope-spike.md](../howto/claude-p-memory-scope-spike.md) (#2736).
- Checked, result: both caps work under our login. The logged-in spike in #1728's plan stopped a run with `--max-turns` ('Error: Reached max turns (1)') and with `--max-budget-usd` ('Error: Exceeded USD budget (0.0001)'). Details: [claude-p-run-caps.md](../howto/claude-p-run-caps.md) (fixed and merged in #2732).
- Checked, result: no, a scheduled workflow is not viable as the 15 min third watcher. Typical lateness is about 2 h (p95 near 3 h) and about 2 of 3 slots are dropped here; at best it is a daily backstop. Details: [github-scheduled-workflow-lateness.md](../howto/github-scheduled-workflow-lateness.md) (#2744); Phase 7 plan, third watcher decision.
- Checked, result: a failing oneshot fired faster than `StartLimitBurst` is refused ("Start request repeated too quickly") and resumes after the interval: a pause, not a stop. `OnFailure=` fires on every real failure but not on refused starts, so a missed run shows only in the journal and the deadman catches it. The 15 min timer is far below the default burst of 5 in 10 s, so defaults stay. Measured on systemd 257 with user units. Details: [systemd-oneshot-start-limits-spike.md](../howto/systemd-oneshot-start-limits-spike.md), [rebuild-phase-2.md](rebuild-phase-2.md) (#2743).
- Checked, result: no merge queue. It needs an organization-owned repo (this one is user-owned, a ruleset with `merge_queue` returned HTTP 422), and moving the repo is the user's security-boundary decision; the batch train stays the merge path. Decisions: [0156-no-merge-queue-now.md](../decisions/0156-no-merge-queue-now.md), [0157-merge-queue-needs-org-move.md](../decisions/0157-merge-queue-needs-org-move.md).
- Checked, result: yes, iOS needs a visible notification for every push (`userVisibleOnly: true`; silent pushes get the subscription revoked); the server needs outbound HTTPS 443 to `*.push.apple.com` (a curl from here completed TLS, the firewall rule list itself is not read: a gsu plan is in the howto); the app port needs HTTPS with a certificate the phone trusts (assume a public CA, not self-signed). Details: [ios-web-push-requirements.md](../howto/ios-web-push-requirements.md) (#2746).
- Checked, result: own Web Push code on the distro's python3-cryptography, not pywebpush (it adds four PyPI packages to review). Decision: [0151-own-web-push-code.md](../decisions/0151-own-web-push-code.md) (status: proposed).
- Checked in part, result: a user unit with `MemoryMax` and `WorkingDirectory` works, and a `claude -p` that stops at the login check peaks at 120-165 MB (a floor). The login is not proven either way: the test host had no login, so unit and shell failed alike. The root-owned system unit with `User=` was not run; its sudo plan waits for approval. Details: [claude-p-in-unit-spike.md](../howto/claude-p-in-unit-spike.md).
- Reddit: thread titles only; the comments were not read.

## 17. Questions for the user (answered)

The user answered on #1728 at 21:27 CST: "Ok sounds good to all". Question 1 got the points now listed as R17-R21.

1. Does this match your vision? Anything missing or wrong?
2. Ship the two #1420 P0 fixes (wake path, an allowed path for the tier S OK review) on the old system now, and freeze only the cards that touch parts being rebuilt or retired? (yes recommended) (Asked as "OK-review tool"; reworded because the manager may not run approve-pr, #1597.)
3. Later approvals: a system user for the hub (gsu, Phase 1) and a GitHub token on VPS A for the deadman (secret, Phase 2). OK to plan with these?
4. systemd timers instead of the cron you named? Cron would lose catch-up after downtime, `OnFailure=` pain and per-job memory limits (section 8). (yes recommended)
5. A gradual switch-over instead of from scratch? The cost: old and new share 2462 MB and the usage quota until Phase 6, and shadow runs cannot write (section 11). (yes recommended)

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
- WebKit, Web Push for Web Apps on iOS and iPadOS: https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/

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
