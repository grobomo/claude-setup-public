# Plan: the manager's duties, shrunk, and running without the manager (#742)
<!-- Index: Manager duties and running without the manager (#742) || draft; duty list, target list, cards A-G -->

Status: card F built (#1136: hourly digest edit on the claude-stuck issue; the second alert on the restart cap is the first line of that body, one @mention). Reviewed by a fresh subagent 2026-12-17 (missing duties, 4 overstated claims, card A unsafe as written; all folded in). Card A's model-approval option waits on the user (security boundary). Builds on [workers-do-all-work.md](workers-do-all-work.md), [role-agents.md](role-agents.md), [auto-refill-queue.md](auto-refill-queue.md) and [route-cards-to-workers.md](route-cards-to-workers.md).

## Goal

The user, claude-comms #742 (2026-12-17): "you are the bottleneck for a lot of processes. Can you list all the processes that you are responsible for? ... document them in a list that we can track in wiki? Need to make that list as small as possible. Plan for what happens if you get shut down, will the system continue to run without you?"

Done when:
- this page lists every duty only the manager (L4) does today, each with what happens while L4 is down;
- every duty that can be automated has a card, and the list below shrinks as they land;
- a weekly count shows how often each duty still needed L4 (the tracking the user asked for);
- an L4 outage of 24 h leaves workers busy and the board moving, with only the target list below waiting.

## Already runs without the manager

Timers on this server (`systemctl --user list-timers`, 2026-12-17). None needs a manager session:

- Card routing: claude-wake.timer (2 min) runs tools/route-cards-to-workers; workers take worker-ok cards from Queued.
- Backlog refill: role-agent-planner.timer (30 min) writes worker cards from unbuilt plan steps (decision 0099).
- Merges: tools/route-merge-green-prs (same tick) merges worker PRs with green CI and a passed auto-review. A refused review or needs-main-review is never merged; it only alerts L4 (route-merge-green-prs:44-54).
- Deploys: deploy-main.timer (5 min) puts main on the live tree, with rollback.
- CI: watch-ci-failures, ci-health and role-agent-ci watch and triage failures. Role cards carry the manager label (file-role-cards.py:68), so they wait for L4 (item 12).
- Approvals: queue-ask.timer (10 min) stages plans already written and posts one ask; the user can run gsu without L4. Writing the plan is item 8.
- Health: run-health-checks, check-disk-usage, office-watchdog, heartbeat.
- Restart: claude-work.timer (5 min) starts the session if none runs; it stops after 3 starts in an hour (ALERT-claude-work).
- Outage alarm: check-manager-session.timer opens one `claude-stuck` issue after 15 min down (a separate script; it does not restart anything).
- Secretary collect: secretary.timer gathers user comments and alerts into the queue. Answering them (`next`, `done`) is L4 (item 3).

## The list: what only the manager does today

Each item: what it is, what happens while L4 is down, and the fix that removes it.

1. PR review the gates could not pass. An auto-review refused it, or the gate said needs-main-review. L4 runs `tools/approve-pr N` or sends it back. Down: those PRs wait; the worker idles on them or moves on. Fix: card A (fewer refusals at the source, plus a read-only recommendation so each L4 decision takes seconds). A model approving PRs is a security boundary: only with the user's yes (question on #742).
2. PRs that touch protected paths (gsu, sudoers, guards; decision 0068). L4 posts the review OK and runs `tools/hand-merge-pr N`. Down: they wait. Stays with L4 on purpose: a worker must never approve a change to its own guards. Target list.
3. Draining the secretary queue: user comments, answers, new issues, and alerts (run approve-pr, needs test steps, conflict with no route, failed board verify). Down: they wait; the user hears nothing. Fix: card E (comments on a card a worker owns go straight to that worker). New visions stay with L4 (item 4).
4. Turning a user vision into a plan and worker cards. Down: no new direction; the planner still refills from existing plans, so workers stay busy for a while. Target list (it is the manager's real job).
5. Worker flags, failed runs, and router alarms (starved, p0-stale; route-cards-to-workers:110, :137), P0 sub-cards and close-out. The router labels a flagged card manager. Down: the card stops. Fix: card B (a script retries a flagged card once when the flag is transient; a role run only writes a read-only diagnosis; rewriting the spec stays L4). Part a (module) built: #1325. Part b (router wiring) built: #1326, card B built.
6. Live checks after deploy (post "live", move to Verify with test steps), and failed deploys (deploy-main alarm file, deploy-main:29). Down: cards sit after merge; a failed deploy stays rolled back. Fix: card C (a scripted smoke check per card, from test steps the worker wrote in the PR; not the worker judging its own work).
7. QA notes (24 h in). Down: the note is late; qa-close still works. Fix: card D (write the note from data: deploy time, errors since, user reactions).
8. gsu plans for root changes outside the protected paths. Down: they wait. Fix: install per-worker gsu (#293, waits on the user's approval).
9. Deploy-main asks ("Write a gsu plan" on non-root roles). Fix: #1131 (fleet roles get the fleet deploy text, no L4 step).
10. Repairing the automation when it breaks (a timer fails, the router stalls). Down: the break stays until L4 returns. Target list, made smaller by card F.
11. Decisions and records (ADRs) and the 6-hourly deep GitHub review. Down: they wait. Mostly part of item 4; the deep review moves to a role run later (not carded yet; measure first).
12. Accepting role cards (CI role, others later): they carry the manager label by design during the 7-day trial (role-agents.md). Fix: after the trial, a role with a good record files worker-ok cards (decision then).
13. Editing role-agent prompts and memory when a role drifts. Target list (part of item 10).
14. Hand work that should be zero: running the router by hand, moving cards, refilling the queue. Already banned (#831, #976); the weekly audit (card G) counts any that happen.

## Target list (what stays with the manager)

- Protected-path PRs (security boundary).
- New user visions -> plans and decisions.
- Repairing the automation itself, when the alarms say it broke.

Everything else gets a card. The user still approves gsu runs, deploy taps and secrets, as today.

## If the manager is shut down

Today (from the timers above): routing, refill, normal merges, deploys, CI watching, gsu runs of staged plans, and health keep running. What stops: items 1, 3, 5, 6, 7, 8, 10 and 12. If the restart cap trips, L4 stays down until someone looks. Workers keep going until their open PRs and flags all wait on L4; then they idle. The planner keeps feeding them, so idleness comes from blocked PRs, not an empty queue.

After this plan: only the target list stops. Card F adds the outage view:
- the `claude-stuck` issue lists what waits on L4 (counts per duty, oldest first), updated hourly;
- transient flags are retried (card B) and merged cards get the scripted live check (card C) whether L4 is up or not;
- no PR the gates refused, and no protected PR, merges without L4. They wait, and the issue says so. (No unaudited model approval during an outage.)

Restart stays as today: office-watchdog restarts the session; a fresh session reads the handoff.

## Cards (all worker-ok, part of #742)

- A: refusal causes: log why each auto-review refused (per check), fix checks that refuse wrongly, and a read-only reviewer role posts a recommendation (approve or send back, with reasons) on the secretary item. No model writes the .ok file (approve-pr:12: approval must not be forgeable).
  Status: first part done (#1137): review-worker-pr logs each refusal (check name) to STATE/refusals.jsonl; audit-manager-role prints the weekly top 3 causes, how many were later approved by hand (a .ok file for that head = false refusal), and one read-only `suggest:` line for the top cause with false refusals (never for secret, URL, @ or ASCII checks). Still open: fixing a check once a week of real data names one; the reviewer role's approve-or-send-back recommendation (waits on the user's yes, #742).
- B: flag retry: a script retries a flagged card once when the flag is transient (timeout, rate limit, conflict); others get a read-only role diagnosis and wait for L4.
- C: scripted live check: after deploy-main applies a merge, run the PR's test steps that a script can run (curl, unit, grep the live tree) and post the result; a failure reopens the card. Status: done (#1139): tools/run-live-checks (deploy-main step 7d) runs the PR body's "Live check:" lines (read-only allowlist, no shell, timeout); pass: one line on the card; fail: output tail plus the manager label.
- D: QA note written from data by a script, posted by `board qa-note`.
  Status: done (#1140): tools/write-qa-notes (#1076) already posted the note; it now also reads the deploy time (first deploy-main.log line after the merged PR), journal errors of the card's units since then, reactions, and open `bug` issues naming the card. Errors or a bug: no note, an alert. The note stays at 9 lines. No separate `board qa-note-auto` verb: the tool is the one writer.
- E: secretary routes comments on a worker's card to that worker (L4 copied only on decisions). Status: done (#1135): decision words (approve, decide, why, stop) and new issues stay with the manager; other comments go to the worker, one log line each.
- F (built, #1136): manager-down digest on the `claude-stuck` issue (counts per duty, oldest first, hourly edit), and the restart cap shown on its first line with one @mention. Duty 1 counts only the refused / OK-is-a-comment alerts the router queues (a needs-main-review PR with no OK comment queues none yet).
- G: duty ledger: the tools L4 uses (approve-pr, hand-merge-pr, secretary done/say, board add/move, route-act) append the duty number to a log; audit-manager-role reports the weekly count per duty. Chat-only decisions leave no trace; the ADR count covers them. This is the tracking list.

## Order

G first (it measures the rest), then E and F (must), then A, B, C, D.

## Tests

Each card ships its own tests and a break-on-purpose step. The plan-level test: a planned 24 h STOP of the manager session (not of workers), after A-G, with the board counts before and after. Only target-list items may be waiting at the end.
