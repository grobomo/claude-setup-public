# Plan: cross-host watch and recovery (#3882)
<!-- Index: Cross-host watch and recovery plan || 9 phases, 2 alert classes; part of #1728 -->
Topics: deploy-and-services security

Status: planned 2026-12-28. Part of #1728. Source: card #3882 (planner draft dl-689ce489). Phase 8 sub-plan: [rebuild-phase-8.md](rebuild-phase-8.md).

## Rule: only two alert classes reach the user

1. Hardware or provider failure, after peer recovery failed.
2. Claude auth failure.

Everything else the hosts handle among themselves.

## As-is (read on main, 2026-12-28)

- ship-backup: built, a clock job every tick (modules/clock/jobs.d/ship-backup.json:1, modules/clock/jobs.d/README.md:6). Install is a manager step, not done here (modules/restore/README.md:47).
- receive-backup: built, checks the manifest (modules/restore/README.md:26); not installed (modules/restore/README.md:47).
- restore-hub --drill: built, restores into a temp dir (modules/restore/restore-hub:8).
- takeback: built, needs a human --go (modules/restore/takeback:11, modules/restore/README.md:80).
- deadman ping and check: built, ping from the main host, check on the VPS (modules/deadman/README.md:7, modules/deadman/README.md:26); the ping key installer exists (modules/deadman/README.md:24); nothing is wired into live settings (modules/deadman/README.md:4).
- office watchdog remote-host check: built, off unless ROUTE_REMOTE=1; a silent host gives one alarm per hour (modules/claude/office-watchdog/README.md:35).
- watch-group beat and check drafts: not installed (modules/deadman/README.md:16, modules/deadman/README.md:17, modules/deadman/README.md:18, modules/deadman/README.md:19).

## Phases

1. **Org chart section**. A cross-host section in wiki/howto/agent-org-chart.md: per part, which host watches it and which host repairs it.
   - Files: wiki/howto/agent-org-chart.md
   - Done when: every part has a watcher host and a repairer host, or a line in the Gap list.
2. **Health status file**. Each host writes one health status file. A peer reads it through a forced-command key that can only print it.
   - Files: modules/deadman/ (new status writer), modules/deadman/install-deadman-ping-key (pattern)
   - Done when: a peer prints the file with that key; any other command is refused.
3. **Repair key and ladder**. A per-host repair key with an allowlist. Ladder: repair, repair again after 5 min, failover, hardware alert. Rule 7 research first: two-host mutual monitoring, peer watchdogs, small-setup failover, a provider API that can reboot a hung host.
   - Files: modules/claude/office-watchdog/, new repair forced command, wiki/decisions/
   - Done when: research summary linked in a decision record; test walks every rung and an off-list command is refused.
4. **Automated drill**. Failover after 15 min down and takeback after 10 healthy min, with no human --go. A decision record supersedes the --go step of takeback.
   - Files: modules/restore/takeback, modules/restore/restore-hub, wiki/decisions/
   - Done when: a harness run fails over and takes back with no --go; the record supersedes the --go step.
5. **Standby manager**. A standby manager on a peer host, holding one lease.
   - Files: modules/restore/, hub lease code, wiki/plans/rebuild-phase-8.md
   - Done when: two managers never hold the lease at once; the standby takes it when the lease expires.
6. **Two alert classes**. Hardware or provider failure after peer recovery failed, and Claude auth failure. Each once per incident, then every 12 h. A test fails when any other class uses those channels.
   - Files: modules/deadman/channels.py, tests/
   - Done when: the test fails on a third class; repeats come only every 12 h.
7. **Security**. One key per job. Keys only in untracked config. Forced commands refuse symlinks and extra args. Backups are checked by SHA-256 before restore.
   - Files: modules/deadman/, modules/restore/receive-backup, modules/restore/restore-hub
   - Done when: tests show a symlink, an extra arg and a bad SHA-256 are each refused.
8. **Drills**. Drills that stop the manager, the hub, the main host network and a worker host.
   - Files: tests/, modules/restore/
   - Done when: each of the four drills ends with the system recovered and one alert at most.
9. **gsu steps file**. One gsu steps file for every key, timer and config of phases 2-7.
   - Files: wiki/queue/NNNN.steps (new file, like wiki/queue/1970.steps)
   - Done when: a dry run of the steps file lists every key, timer and config from phases 2-7.
