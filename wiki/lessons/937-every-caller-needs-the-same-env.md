# Lesson: a tool that shares state must read the same settings in every caller (#937)

**Lesson:** when two callers write one state file, a caller with fewer settings can undo the other's work. Read the settings from the same file in every caller, not only from the process env that one service happens to set.

- Seen 2026-12-16 (#823): claude4 had no cards for 24 min and the app showed "Alarm: OK". The office watchdog ran `worker-alarm show` without the wake env, so its roster fell back to claude2 only. It pruned `claude4:nocards` from the shared `worker-alarm.json` every 5 min, so the 5-min NO CARDS clock never reached its threshold.
- Fix: `tools/worker-alarm` fills missing ROUTE_*, ALARM_*, STATE_DIR and WORKER_STATUS_DIR from `claude-wake.env`; the process env still wins.
- Check: run the tool under `env -i` (no env at all, like a bare service) and compare with the env-sourced run. `tests/test_worker_alarm.sh` A8 does this.
- Test gotcha: once a tool reads a file under `~`, its tests must point that path at a temp file, or they read the tester's real settings.
