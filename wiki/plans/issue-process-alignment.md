# Plan: issue process alignment (#245)
<!-- Index: Issue process alignment (#245) || proposed -->

Status: building: runner repair column and comms-app restart guard built (#245, 2026-12-13); RCA-per-fix, routing file-overlap rule built (#877: the route step holds a Queued card whose Plan paths overlap a Now card); L1 limits 1-4 left. The user (#245): new issues go to an L1 agent (now L2), then the secretary routes cards to workers; the secretary keeps issue, board and receptionist chat up to date; item 6 auto-repair.

Related: [l1-support-agent.md](l1-support-agent.md), [route-cards-to-workers.md](route-cards-to-workers.md) (#239), [subagent-model-rules.md](subagent-model-rules.md) (#246), [health-checks.md](health-checks.md) (#224), [github-secretary.md](github-secretary.md).

## Flow
```
new issue
  -> L1: research, triage, label
     (easy answer? reply + link)
  -> Queued, by priority
  -> secretary route: idle worker
  -> worker: PR, issue, wiki
  -> me: grade, review, ship
  -> secretary: board, chat
```

## Failure points and fixes
1. L1 does something wrong. L1 may only reply, label, set priority and move cards; it never edits code or runs sudo. Every action is logged; I spot-check a sample daily.
2. Too many interrupts. A fixed list may interrupt a worker: gsu failure, CI red on main, security alert. Everything else waits in Queued.
3. Stale wiki answers. L1 replies start "From the wiki:" and link the page.
4. Silent priority changes. L1 comments "P3 -> P2 because ..." so the user can override.
5. Two workers in one file. The route step skips a card whose files (named in its plan, or guessed by L1) overlap a card in progress.
6. Something breaks (secretary, app, timers). Auto-repair, below.

## Auto-repair (item 6)
Built into the health-check runner (#224), so one manifest holds check and repair:
```
name every repair
app  5m    restart comms-app
secr 5m    rerun secretary
```
1. Layer 1, systemd: every long-running user service gets `Restart=on-failure`, `RestartSec=10`, and a loop guard (`StartLimitBurst=3`, `StartLimitIntervalSec=300`), so a crash heals in seconds without any script (Red Hat, systemd automate recovery).
2. Layer 2, repair rules: when a check fails, the runner runs its repair action from a short allow-list: restart a user unit, re-run a timer's service, reset a failed unit (`systemctl --user reset-failed`), remove a stale lock older than its max age. No free-form commands.
3. Verify: re-run the check 30 s later. Fixed -> one line on the Health issue ("app down, restarted, ok"). Still broken -> try once more, then stop and post "needs a look" plus the last 20 log lines, and wake me (claude-wake) to fix it myself.
4. Limits: at most 3 repairs per check per hour (no restart loops); never root actions. A problem that needs root (disk full in /var, a system unit) becomes a gsu plan for the user to run, posted on the Health issue.
5. Learning: each repair that needed me becomes a new rule or a code fix, recorded in wiki/lessons.md.

## Order of work
1. #224 health runner with repair column (needs the user's go on #224).
2. Restart= and loop guard on all user services (small, any time).
   Checked 2026-12-12 (`systemctl --user` unit files): only comms-app.service runs long, and it already has `Restart=on-failure` (`RestartSec=30`). The systemd default limit is 5 starts per 10 s (`man systemd-system.conf`: DefaultStartLimitBurst, DefaultStartLimitIntervalSec), and with a 30 s wait it never trips, so a crash loop restarts forever. A tight guard (3 per 300 s) would leave the unit failed with nothing to bring it back, so it ships together with step 1, whose repair column runs `reset-failed` and restarts.
3. #239 routing, then L1 triage limits (1-4 above).

## Tests
Fake failing check -> repair runs once, verify passes, one post. Repair that fails -> second try, then "needs a look", no third try. 4th failure in an hour -> no repair. Unknown repair action in the manifest -> rejected at load. Mutation: drop the per-hour limit -> the loop test fails.

## Research (rule 7)
- Red Hat, systemd automate recovery: Restart=on-failure, StartLimitBurst loop guard, OnFailure= recovery units (redhat.com/sysadmin/systemd-automate-recovery).
- Baeldung, systemd service fail notification (OnFailure= for alerts).
- GitHub: user-unit Restart=on-failure gist (gist.github.com/pbelskiy/ea7e11b93ce817648b07e75848b7c1ea); OpenVPN commit using on-failure as upstream's recommended mode. No ready-made user-level self-healing project found, so we build the small runner.
- Reddit (r/sysadmin, community opinion): searched through the quarantine tool; nothing on point.

## Progress
- 2026-12-13 (claude2, #245 PR 1): the runner's repair column. `checks.conf` has a `FIX` column; `restart-unit:UNIT` is the only action. Two tries 30 s apart, 3 per check per hour, a fixed repair leaves a closed card as the record, a failed one goes into the P1 card. Differences from the plan above: no pinned Health issue (the runner opens cards since #224, so a fix is a closed card); guards from wiki/plans/health-checks.md (allow-list, deny list, unit must be failed/inactive, no ship running) are included. Not yet: `clear-lock` and `rerun` actions (restart-unit also starts a oneshot timer service, so rerun may not be needed), the wake after a failed repair (the P1 card already reaches the secretary), the heartbeat for a dead runner, RCA per fix, and the step 2 loop guard on comms-app.service.
- Next PRs, each small: (a) a comms-app check that uses `restart-unit:comms-app.service`, plus the step 2 loop guard; (b) RCA-per-fix (wiki/plans/health-checks.md); (c) #239 routing file-overlap rule and L1 limits 1-4.

## Phases

Items 1-4 are built. Items 5-8 are the L1 (now L2) limits, failure points 1-4 above: one small card each.

1. Health runner repair column (built: #245)
2. Comms-app restart guard (built: #245)
3. RCA per fix (built: #245)
4. Routing file-overlap rule (built: #877)
5. L2 may only reply, label, set priority and move cards; log every action (failure point 1) (built: #1108)
6. Fixed interrupt list: only gsu failure, CI red on main and security alert interrupt a worker (failure point 2) (built: #1123)
7. L2 replies start "From the wiki:" and link the page (failure point 3) (built: #1257)
8. L2 priority changes are commented "P3 -> P2 because ..." (failure point 4) (built: #1268)
