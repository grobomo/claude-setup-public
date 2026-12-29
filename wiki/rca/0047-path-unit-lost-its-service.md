# 0047: a .path unit lost its .service and nothing restored it
<!-- Index: RCA 0047: .path unit without its .service || deploy-main now restores it; retire-units resets failed (#4088) -->

Found: 2026-12-29, planner draft dl-e44f63f2, card #4088 (part of #1728).

## Symptom
`systemctl --user --failed` lists claude-sudo-audit-post.path ("Unit claude-sudo-audit-post.service not found", result resources) and qa-notes.service (not-found, failed). The .service was there on 2026-12-23 22:03 and gone by 2026-12-24 20:54; the .path stayed enabled.

## Cause chain
1. Why did the path fail? Its .service file was missing.
2. Why was it missing? Not proven. The window holds the #2571 fold (merged 2026-12-23), which made the retire loops remove OLD.timer and OLD.service; the guard that keeps the .service when OLD.path exists is in the same change (lesson 2571). The deploy log of those days is not on this host, so the deleting run cannot be named. The two other unit deleters read (retire-units.sh, install-worker-user-units.sh) both guard .path units today.
3. Why was it not restored? The service is written by a heredoc in install-sudo-audit-github-record.sh, so git has no copy. sync_units and rerender_units in tools/deploy-main only refresh units that are already installed, and install_new_units only looks at units ADDED by a commit.
4. Why did nothing flag it? check-unit-drift compares installed units with renders, so a unit absent on both sides is no orphan.
5. Why does qa-notes stay failed? It was folded into user-jobs.d (#2605), its files removed, but retire-units.sh never ran reset-failed, so the failed state outlived the unit.

## Choice
- tools/deploy-main restore_orphan_paths runs each tick (before the nothing-new exit): for each installed .path with no .service it renders the installers of unit-installers.list into a temp dir (NO_SYSTEMCTL=1, no sudo) and copies the missing .service back, one log line per unit, then daemon-reload. No alert (card: no user alerts); a unit no installer renders logs a WARN.
- retire-units.sh runs reset-failed on OLD.timer and OLD.service of every listed unit, even when the files are long gone. A unit that still has a .path keeps its .service state (it is live).
- Tests: tests/test_deploy_main_path_without_service.sh, tests/test_retire_units_reset_failed.sh; a mutation to each fix fails them.
- Left open: the deleter. If it recurs, the new log line names the day.

## Follow-up (2026-12-29): the .service came back, the .path stayed failed
- Symptom: deploy-main.log says "restored missing claude-sudo-audit-post.service for claude-sudo-audit-post.path" at 13:25:05 CST, but 2 minutes later `systemctl --user --failed` still listed the .path (ActiveState=failed, Result=resources, StateChangeTimestamp 2026-12-24 20:54:19). New gsu audits kept waiting for the hourly clock job (modules/clock/user-jobs.d/claude-sudo-audit-post) instead of posting at once.
- Why: restore_orphan_paths only copies the .service back and runs daemon-reload. A failed path unit "will not watch the paths anymore until restarted" (systemd.path(5), TriggerLimitIntervalSec=). Nothing resets or starts it.
- Why nothing caught it: tests/test_deploy_main_path_without_service.sh checks that the file is back and that daemon-reload ran, not that the .path is active. The card's symptom (the --failed listing) was never the test, and PR 3665 merged without a How to test section, so no one checked the outcome.
- Stopgap (manager, 13:27 CST): `systemctl --user reset-failed` and `start` on the .path; it now shows active/waiting.
- Options: A. after the daemon-reload, for each .path the function restored: reset-failed and start it (chosen: narrow, touches only units it repaired). B. every tick, restart any failed .path that has its .service: rejected, it would hide a trigger-limit loop that systemd stopped on purpose. C. rely on the hourly clock job: rejected, posts wait up to an hour and the unit stays listed as failed.
- Fix: delegated (A), with a test that the restored .path ends active; a mutation that drops the start must fail it.
