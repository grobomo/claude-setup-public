<!-- Index: modules/monitoring README || what each monitoring part does, how to run its tests (#2374) -->
# Monitoring

Watchers that run on the server by timer: disk, health checks, logins, leaks, tokens, security drift. Each part has its own README (security-checks has its notes in the script header). This page is the map (#2374, part of #1728).

## Parts

- `check-sudo-log-span`: no-root check (stat only) that the `/var/log/sudo.log*` copies cover at least 24 h (newest mtime minus oldest); less is one level 2 master-log line, no file is a level 1 skip (#4070, part of #2056). Run daily by the clock user job `modules/clock/user-jobs.d/check-sudo-log-span` (#4352).
- `cleanups/`: one minutely timer runs the housekeeping jobs (disk snapshot, scratch, podman, done cards) under one lock (#1861).
- `disk-monitor/`: disk-fill cards at 70/80/90% and daily cleanup of Claude scratch dirs (#720); its jobs are called by `cleanups/`.
- `health-checks/`: one manifest (`checks.conf`), one timer; `run-health-checks.py` runs each due check and opens a card on failure (#224).
- `heartbeat/`: the server sends a heartbeat; a check on GitHub notices when it stops (server down).
- `host-resources/`: `sample-host-resources.py` logs one CPU, RAM, disk and PSI sample a minute, with the top 5 cgroups by CPU, to `~/.local/state/claude-setup/host-resources/` (`latest.json`, `samples.jsonl`, last 24 h); `--show` prints the phone view. Run by the fast-lane clock job `sample-host-resources` (#5006, part of #1728; decision 0352). Test: `bash tests/test_sample_host_resources.sh`.
- `janitor/`: daily job (run by `cleanups/`) that moves old files to a purgatory after 30 days and deletes them after 60 days only if git or restic has them (#3975, decision 0270).
- `leak-scan/`: daily leak scan of every repo Claude owns, all branches.
- `master-log-part-silent/`: daily check that every part with a rules file or a writer call wrote a master-log line in the last 7 days; else one level 2 `guard.part-silent` line (#2967).
- `repo-fingerprints/`: daily fingerprint of the account's old repos (refs via the API, no clone); a change opens a card.
- `review-rcas/`: weekly `claude -p` review of `wiki/rca/`; a repeated class becomes a process-change card (#524).
- `root-copy-drift/`: read-only daily check (clock job `root-copy-drift`) that root copies lag main: files under /opt/claude-setup, plus units in /etc/systemd/system with a unique name in main, compared by git blob hash with origin/main. Exit 2 and a level 2 master-log line naming the files (no content) when any lag; skip rendered units in `ignore.list` (#2950).
- `scheduled-jobs/`: lists every systemd timer, grouped by cadence, failed first (#193).
- `security-checks/`: one daily timer runs the folded security jobs under one lock (`run-security-checks.sh`, #1863).
- `security-digest/`: daily security summary (SSH logins and more) posted to a private issue.
- `security-guard/`: flags drift of security boundaries against a baseline (#258).
- `ssh-login-alert/`: every SSH login becomes a comment on a private issue.
- `sysadmin-scan/`: daily non-root host checks (`check-*.sh`) run by the security runner; one card per finding until it clears (#3972).
- `token-inventory/`: list of every credential (never the value), checked every 6 hours: owner, mode, expiry.
- `vpn-login-alert/`: a post on a private issue when a WireGuard peer connects.

## First time

Read the part's README, then run its `install-*.sh` (safe to re-run). `cleanups.timer` is installed by `modules/claude/continuous-work/install-continuous-work.sh`; `health-checks/` and `scheduled-jobs/` have their steps in their README.

## Tests

Each part keeps its tests in `PART/tests/`. Run one:

    M=modules/monitoring
    T=$M/leak-scan/tests
    bash $T/test_scan_all_repos.sh

`tools/run-local-tests` runs the ones that match the changed files. `tests/test_monitoring_readme.sh` checks this page names every part.

## First steps

Pick one part, read its README, then
run its test. Start with the leak scan:

```
M=modules/monitoring/leak-scan
bash $M/tests/test_scan_all_repos.sh
```

Expected: the last line says "failed 0".
