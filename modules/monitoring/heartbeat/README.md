# heartbeat: know when the server is down

Every watcher on the server (watchdog, wake timer, alerts) stops when
the server stops. This module adds a check that runs somewhere else:
on GitHub.

- `send-heartbeat.sh` (timer, every 15 min) writes the current time
  into one GitHub issue (label `heartbeat`). No hostname, IP or
  username goes into it.
- `check-heartbeat.py` runs on GitHub every 3 hours
  (`.github/workflows/check-heartbeat.yml`). Time older than 60 min:
  it opens one issue labelled `server-down`, and GitHub notifies you.
  When the heartbeat returns, it closes that issue.
- Second watchdog: the heartbeat also carries `queue-last-ok-epoch`
  (the secretary's last good GitHub collect, if installed). Server
  alive but no collect for 30 min: one `secretary-down` issue.
- Third watchdog: `queue-oldest-min` (oldest GitHub item Claude has
  not closed). Over 120 min while the server is alive: one
  `claude-stuck` issue (hung or stuck session).
- Fourth watchdog (#99): `claude-login` and
  `claude-login-expires-epoch` (from `claude auth status`; email and
  org are never sent). Logged out, or login ends within 3 days
  (`LOGIN_WARN_DAYS`): one `claude-login` issue. Local state only: a
  login revoked on Anthropic's side may still read "yes".
- Fifth watchdog (#521): `health-last-run` (run-health-checks.py
  writes `health-last-run` in the state dir on every run). Older than
  10 min (`HEALTH_MAX_AGE_MIN`): one `health-down` issue, closed when
  the runner is back. Missing or `none` (old sender, runner not
  installed): no alarm.
- On the server (#304, decision 0054): `check-manager-session.py`
  (timer retired in #2619) asks the watchdog's own test,
  modules/claude/continuous-work/manager-running (#3922): a manager
  runs while the Claude lock is held or a lockless claude of this
  user runs. No
  manager session for more than 15 min (`DOWN_MAX_MIN`): one
  `claude-stuck` issue, closed when the session is back. GitHub's
  cron runs too rarely for this (twice a day in RCA #303). STOP-ALL
  and a fresh PAUSE are on purpose: no alarm.
  While the issue is open the server EDITS its body hourly (no new
  comment) with what waits on the manager: per duty number of
  wiki/plans/manager-duties.md the count and the oldest age (refused
  PRs, protected PRs, secretary queue, flagged cards, manager-labelled
  Queued cards; #1136). If the watchdog hit its restart cap
  (`ALERT-claude-work`) the first line says so.
- Alerts @mention and assign the repo owner (GitHub Mobile can push
  on mentions/assignments).

## Parts
- `send-heartbeat.sh`: writes the time and queue health into the heartbeat issue.
- `send-heartbeat.service`: runs the sender once.
- `send-heartbeat.timer`: fires every 15 min.
- `check-heartbeat.py`: runs on GitHub, opens an issue when the heartbeat is old.
- `check-manager-session.py`: (clock job user-jobs.d/check-manager-session since #3451) opens `claude-stuck` when no manager session runs for 15 min.
- `check-app-from-other-host`: asks the app's health URL from a second server.
- `install-heartbeat.sh`: installs the sender; retires the old session-check timer.
- `tests/`: the heartbeat and off-host check tests.

## First-time setup
The check runs in your PUBLIC fork of the setup repo (free CI;
decision 0026). The heartbeat issue is public: it holds only times,
disk use % and queue health (no hostname, IP or username).
1. In your fork: Actions tab -> enable workflows, then enable
   `check-heartbeat` (GitHub turns scheduled workflows off in forks;
   GitHub docs, disabling-and-enabling-a-workflow).
2. On the server, as your normal user:

       R=OWNER/YOUR-PUBLIC-FORK
       sh install-heartbeat.sh $R

3. Test the alert: run the workflow by hand with max_age_min 0
   (Actions tab, or `gh workflow run check-heartbeat -f max_age_min=0`),
   then once more normally: the alert closes.

Public repo safety: only heartbeat issues written by the repo OWNER
count (a stranger's fake cannot hide a dead server); applying labels
needs triage access anyway (GitHub docs, managing-labels).

## Off-host app check (#1623, from #1620)
`check-app-from-other-host` answers "does the comms app answer?" from a
SECOND server. `check-app-port.sh` runs on the app's own host, so when
RAM runs out both fail together and nobody is told. This one does not
share that failure.
- A health check (`app-from-other-host`, every 1 min, #1870; it
  skips itself on a host with no config file) curls the health URL with a 5 s timeout.
- 2 fails in a row: ONE issue labelled `app-down` (GitHub notifies the
  owner). Still down: no second issue. App back: comment and close.
- A state dir (`~/.local/state/claude-setup/app-check`) holds the fail
  count, so one blip (a flap) never opens an issue.
- The URL lives in an untracked file, never in the repo.

First-time steps, on the second server, as your normal user (needs
`gh` logged in with issue rights on the repo):
1. Write `~/.config/claude-setup/app-check.env`:

       APP_CHECK_URL=http://H:P/health
       APP_CHECK_REPO=OWNER/REPO
       APP_CHECK_NOTIFY=YOUR-LOGIN

   (`APP_CHECK_NOTIFY` is optional.)
2. Create the label:

       R=OWNER/REPO
       gh label create app-down -R $R
3. Nothing to install: the health-check runner runs it (line in
   modules/monitoring/health-checks/checks.conf). An old
   `check-app-from-other-host.timer` is disabled by
   install-heartbeat.sh; or by hand:

       S="systemctl --user"
       T=check-app-from-other-host
       $S disable --now $T.timer

4. Test: set a wrong port in the env file, wait 2 min: an `app-down`
   issue appears. Fix the port: it closes within a minute.
Undo: remove the config file (the check then skips itself).
Test: `bash tests/test_check_app.sh` (fake curl and gh).

## Limits (GitHub docs, events-that-trigger-workflows, "schedule")
- Scheduled runs can be late at busy times, and some can be dropped.
  Expect to hear within about 3-4 hours, not minutes.
- They run only from the default branch.
- Public repos: schedules switch off after 60 days with no activity.
  The sender turns the check back on while the server is alive
  (HEARTBEAT_WORKFLOW in heartbeat.env; a manual disable is left alone).
- Cost: none in a public repo (standard runners are free there).

## Undo

    S="systemctl --user"
    T=send-heartbeat
    $S disable --now $T.timer

## Master log (#2921)

When the server-down alert opens, `check-heartbeat.py` adds one line to `tools/master-log` (part `heartbeat`, kind `heartbeat.missing`, level 2); when it closes, one at level 1. A missing or failing master-log never changes the check. `modules/pain/master-log-rules/` has no `heartbeat.json` yet, so the line is capped at level 1 by the rules layer until one is added.

## Tests

    bash tests/test_heartbeat.sh

It uses a fake gh and no network. `tests/test_heartbeat_master_log.sh` covers the master-log lines.
