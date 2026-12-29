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
