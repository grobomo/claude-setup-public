# Plan: heartbeat + dead man's switch (card #46)
<!-- Index: Heartbeat + dead man's switch (#46) -->

Status: done 2026-12-07 (live since 01:20; issue #59). Since 05:00 the
heartbeat also carries the secretary's last collect (`secretary-down`
alert). Approved by user 2026-12-07 (card #46).

Why: every watcher today (watchdog, wake timer, alerts) runs ON the
server. If the server stops, nothing tells the user.

## Parts (module `modules/monitoring/heartbeat`)

1. `send-heartbeat.sh` + user timer, every 15 min: rewrites the body of
   one issue (label `heartbeat`, title "Server heartbeat") with
   `last-seen-epoch: N`, the time in UTC, disk use of `/` and the home
   folder. One REST call (not the GraphQL budget). No hostname, IP or
   username in the body (rule 8). Issue edits send no notifications.
2. `check-heartbeat.py`, run by `.github/workflows/check-heartbeat.yml`
   on GitHub every 3 hours (cron `17 */3 * * *`, about 12% of free
   minutes): reads the heartbeat issue. Older than MAX_AGE_MIN (default
   60) -> opens ONE issue labelled `server-down` (GitHub notifies the
   repo user). Fresh again -> comments and closes it. No heartbeat
   issue at all -> fails the run (GitHub emails on failed runs).
3. Installer: creates the labels and the issue once, saves the issue
   number in `~/.config/claude-setup/heartbeat.env`, enables the timer.

## Limits (from GitHub docs, to cite in README)
- Scheduled runs can be delayed at busy times; a down server is noticed
  within about 3-4 hours, not minutes.
- Scheduled workflows run from the default branch only.
- Public repos: schedules are disabled after 60 days without repo
  activity (config snapshots commit often, so not expected).

## Tests
- check: fresh -> nothing; stale -> one alert (not two on the next run);
  fresh after alert -> alert closed; missing issue -> exit non-zero.
  Fake `gh` (like tests/test_board.sh).
- send: body format, no hostname/username in it, one API call.
- Break-it for each.

## Login alert (#99, 2026-12-09)
Need: the Claude login expired unnoticed (#99).
- send: `claude auth status` (JSON; rc 1 when logged
  out) -> `claude-login: yes|no|unknown` and
  `claude-login-expires-epoch: N|none`. Only these two
  fields leave the server (the JSON also has email and
  org: never sent). Cost measured: 1.5 s per run.
- check: one `claude-login` alert while the login is
  `no`, or expires within LOGIN_WARN_DAYS (3); closed
  when fixed. `unknown` (no claude binary) = no alert.
- Limit: auth status reads local state; a token
  revoked server-side may still say yes (claude-stuck
  then catches it).
- Tests: fake claude binary (logged in, logged out,
  expiring, missing); break-it.

## Progress
- 2026-12-07 01:20 CST: built, installed (issue #59, 15-min timer),
  live alert test passed (#61 opened, not duplicated, closed). Live run
  found a bug fakes could not: explicit `permissions` drops `contents`,
  so checkout of a private repo fails. Open: user confirms the phone
  got a notification for #61.
