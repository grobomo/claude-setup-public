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
- Alerts @mention and assign the repo owner (GitHub Mobile can push
  on mentions/assignments).

## First-time setup
1. Copy `.github/workflows/check-heartbeat.yml` into your repo.
2. On the server, as your normal user:

       sh install-heartbeat.sh OWNER/REPO

3. Test the alert: run the workflow by hand with a short limit, or
   stop the timer for over an hour.

## Limits (GitHub docs, events-that-trigger-workflows, "schedule")
- Scheduled runs can be late at busy times, and some can be dropped.
  Expect to hear within about 3-4 hours, not minutes.
- They run only from the default branch.
- Public repos: schedules switch off after 60 days with no activity.
- Cost: about 248 runner-minutes a month (private repo free plan:
  about 2,000).

## Undo

    systemctl --user disable --now send-heartbeat.timer

## Tests

    bash tests/test_heartbeat.sh   # fake gh, no network
