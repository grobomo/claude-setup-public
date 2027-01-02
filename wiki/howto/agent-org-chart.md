# Agent org chart: each running part with its starter, restarter and watcher
<!-- Index: Agent org chart || every unit, clock job and named part: what starts, restarts and watches it (#3878, part of #1728) -->

One entry per running part: the unit files under modules/ (*.service, *.timer), the clock jobs (jobs.d, user-jobs.d, user-jobs-fast.d), and the named parts: hub, router, planner, secretary, merge sweep, watchdog, deadman, the receptionist, workers claude2 to claude6. Each entry has the same seven fields: Does, Starts, Restarts, Watched by, Reports to, Channel, Level does.

How to read it:
- Clock jobs share one chain: the clock lane starts them, the next due tick is the only restart, cleanups.service OnFailure= is the watcher, and the master log is the report. The chain is repeated in each entry on purpose, so one entry can be read alone.
- "Level does" uses the master-log levels (wiki/plans/master-log.md, section 3).
- The test tests/test_agent_org_chart.sh keeps the page complete: a new unit or job without an entry fails it. A code line over 38 columns fails it too (phone width).
- When a part changes, edit its entry in the same PR. The text in each entry was read from the unit file, the job script and the module READMEs on the day of writing (#3878); a field that says "nobody named" means no watcher was found, not that none can exist.

## Units

### claude-merge-sweep.service (unit)
- Does: Merge green worker PRs (merge sweep)
- Starts: claude-merge-sweep.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### claude-merge-sweep.timer (unit)
- Does: Merge green worker PRs (merge sweep)
- Starts: systemd, on schedule: every 2min
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: claude-merge-sweep.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### claude-wake.service (unit)
- Does: Wake an idle Claude on new board activity
- Starts: claude-wake.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### claude-wake.timer (unit)
- Does: Wake an idle Claude on new board activity
- Starts: systemd, on schedule: every 2min
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: claude-wake.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### claude-work.service (unit)
- Does: Start Claude continuous work session (if none is running)
- Starts: claude-work.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### claude-work.timer (unit)
- Does: Autostart and watchdog for the Claude work session
- Starts: systemd, on schedule: every 5min
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: claude-work.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### deploy-main.service (unit)
- Does: Deploy main to the live tree (rollback on failure)
- Starts: deploy-main.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### deploy-main.timer (unit)
- Does: Deploy main every 5 minutes
- Starts: systemd, on schedule: every 5min
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: deploy-main.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### weekly-report-failed.service (unit)
- Does: A report job failed
- Starts: systemd, as OnFailure= of weekly-report.service
- Restarts: never; it runs once per failure of its target
- Watched by: nobody: it is the alarm, nothing checks that the alarm ran
- Reports to: the journal, tag weekly-report-failed
- Channel: journal line from logger or echo (a pain call where the unit says so)
- Level does: journal only: no master-log level of its own

### weekly-report.service (unit)
- Does: Report jobs in turn (claude-setup #1864)
- Starts: weekly-report.timer
- Restarts: none; the timer starts the next run
- Watched by: weekly-report-failed.service (OnFailure=: a failed run raises it)
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### weekly-report.timer (unit)
- Does: Report jobs: reflection, digests, RCA review, process note
- Starts: systemd, on schedule: *-*-* 05,08,18:00:00 America/Chicago
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: weekly-report.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### clock-failed.service (unit)
- Does: Clock tick failed
- Starts: systemd, as OnFailure= of clock.service
- Restarts: never; it runs once per failure of its target
- Watched by: nobody: it is the alarm, nothing checks that the alarm ran
- Reports to: the journal, tag clock-failed
- Channel: journal line from logger or echo (a pain call where the unit says so)
- Level does: journal only: no master-log level of its own

### clock.service (unit)
- Does: Clock tick: reminders, journal entry, local mirror
- Starts: clock.timer
- Restarts: none; the timer starts the next run
- Watched by: clock-failed.service (OnFailure=: a failed run raises it)
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### clock.timer (unit)
- Does: Clock tick every 15 minutes
- Starts: systemd, on schedule: *:0/15
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: clock.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### comms-app-dev.service (unit)
- Does: Comms web app, DEV copy: own state, ports and banner (claude-setup #1436, plan wiki/plans/versioning-and-releases.md)
- Starts: systemd user manager, at login or boot
- Restarts: systemd, Restart=always
- Watched by: the health checks (live-app snapshot, snap-live-app) for the live copy; nobody named for the dev copy
- Reports to: its journal and the phone app
- Channel: HTTP on the WireGuard address
- Level does: none of its own

### comms-app.service (unit)
- Does: Comms web app on the WireGuard address (claude-setup #74)
- Starts: systemd user manager, at login or boot
- Restarts: systemd, Restart=always
- Watched by: the health checks and the snap-live-app clock job
- Reports to: its journal and the phone app
- Channel: HTTP on the WireGuard address
- Level does: none of its own

### score-user-messages (clock job)
- Does: scores new user messages pain, neutral or pleasure with claude -p, then writes the day and week rollups into the private state dir (#4446)
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 60 tick(s)); a 10 s launcher that starts the work detached (setsid, flock)
- Restarts: not restarted: the next due tick runs it again (timeout 10 s, launcher only); a run still holding the lock skips the tick
- Watched by: nothing on failure: the launcher always exits 0, so no job.failed line and no OnFailure= pain call; a scoring failure shows only in score-user-messages.log (#4576)
- Reports to: private state files user-sentiment-day.txt and user-sentiment-week.txt (mode 600); errors to score-user-messages.log; nothing is pushed
- Channel: none to the hub; the private log file only
- Level does: no levels: a failure stays in the log file until someone reads it

### p0-file-cards (clock job)
- Does: files one Queued card per user key that has none, by running tools/route-start --file-cards (#4624)
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher that starts its own transient unit (flock, 300 s cap)
- Restarts: not restarted: the next due tick runs it again; a run still holding the lock skips the tick
- Watched by: worker-alarm still_out (asks p0_step.py named); an empty p0-step-file-cards.log means it never ran
- Reports to: dated lines in planner-run/p0-step-file-cards.log, including each fail-open path; new cards on the board
- Channel: none to the hub; the log file and the board
- Level does: no levels: a failure stays in the log file until the alarm names the key

### sample-host-resources (clock job)
- Does: records one CPU, RAM, disk and PSI sample a minute plus the top 5 cgroups by CPU (#5006, decision 0352)
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 1 tick(s)); inline, no launcher (reads /proc and cgroup files, under 1 s, timeout 10 s)
- Restarts: not restarted: the next tick runs it again
- Watched by: the clock runner (modules/clock/jobs.py) posts a clock-job-failed pain case on a nonzero exit or timeout; a stale latest.json shows it stopped
- Reports to: private state files host-resources/latest.json and samples.jsonl (capped); nothing is pushed
- Channel: none to the hub; the state files only
- Level does: no levels: readers (later shedding step, comms app view) act on latest.json

### send-push-subs.service (unit)
- Does: Copy push-subs.json to the VPS (decision 0171)
- Starts: send-push-subs.path (a change to the file); also the send-push-subs clock job, hourly
- Restarts: none; the clock job retries every 4th tick
- Watched by: no named watcher of its own: a failed run is only in the journal
- Reports to: the VPS copy of push-subs.json
- Channel: ssh to the VPS
- Level does: none of its own

### claude-hub.service (unit)
- Does: claude-setup hub (tasks, leases, journal) on a Unix socket
- Starts: systemd user manager, at login or boot
- Restarts: systemd, Restart=always
- Watched by: the clock tick (clock-failed.service on a hub-down tick); the deadman ping
- Reports to: the hub journal and its own database
- Channel: Unix socket to clients; journal for itself
- Level does: the hub imports master-log level 2+ lines as pain signals; its own failure is a pain call from the clock

### cleanups-failed.service (unit)
- Does: Cleanups: a job failed (pain call, claude-setup #1861)
- Starts: systemd, as OnFailure= of cleanups.service
- Restarts: never; it runs once per failure of its target
- Watched by: nobody: it is the alarm, nothing checks that the alarm ran
- Reports to: the journal, tag cleanups-failed
- Channel: journal line from logger or echo (a pain call where the unit says so)
- Level does: journal only: no master-log level of its own

### cleanups.service (unit)
- Does: Cleanups: disk, scratch, podman, cards, memory (claude-setup #1861)
- Starts: cleanups.timer
- Restarts: none; the timer starts the next run
- Watched by: cleanups-failed.service (OnFailure=: a failed run raises it)
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### cleanups.timer (unit)
- Does: Run the cleanup jobs that are due, every minute (claude-setup #1861)
- Starts: systemd, on schedule: minutely
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: cleanups.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### send-heartbeat.service (unit)
- Does: Send the server heartbeat to GitHub (claude-setup)
- Starts: send-heartbeat.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### send-heartbeat.timer (unit)
- Does: Server heartbeat every 15 minutes
- Starts: systemd, on schedule: *:00/15
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: send-heartbeat.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### security-checks-failed.service (unit)
- Does: Security checks failed
- Starts: systemd, as OnFailure= of security-checks.service
- Restarts: never; it runs once per failure of its target
- Watched by: nobody: it is the alarm, nothing checks that the alarm ran
- Reports to: the journal, tag security-checks-failed
- Channel: journal line from logger or echo (a pain call where the unit says so)
- Level does: journal only: no master-log level of its own

### security-checks.service (unit)
- Does: Daily security checks: cloud cert, repo fingerprints, tokens, leak scan (#1863)
- Starts: security-checks.timer
- Restarts: none; the timer starts the next run
- Watched by: security-checks-failed.service (OnFailure=: a failed run raises it)
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### security-checks.timer (unit)
- Does: Daily security checks (#1863)
- Starts: systemd, on schedule: daily
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: security-checks.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### claude-guard-root-scan.service (unit)
- Does: Security guard root scan (sudoers, sbin, sshd, wg)
- Starts: claude-guard-root-scan.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### claude-guard-root-scan.timer (unit)
- Does: Security guard root scan every 15 min (#258)
- Starts: systemd, on schedule: *:0/15
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: claude-guard-root-scan.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### login-alerts-failed.service (unit)
- Does: A login-alert job failed (claude-setup, #1862)
- Starts: systemd, as OnFailure= of login-alerts.service
- Restarts: never; it runs once per failure of its target
- Watched by: nobody: it is the alarm, nothing checks that the alarm ran
- Reports to: the journal, tag login-alerts-failed
- Channel: journal line from logger or echo (a pain call where the unit says so)
- Level does: journal only: no master-log level of its own

### login-alerts.service (unit)
- Does: Post new SSH and VPN logins to private GitHub issues (claude-setup, #1862)
- Starts: login-alerts.timer
- Restarts: none; the timer starts the next run
- Watched by: login-alerts-failed.service (OnFailure=: a failed run raises it)
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### login-alerts.timer (unit)
- Does: Post new SSH and VPN logins to GitHub every minute (claude-setup, #1862)
- Starts: systemd, on schedule: every 1min
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: login-alerts.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### login-root-jobs-failed.service (unit)
- Does: A root login-alert job failed (claude-setup, #1862)
- Starts: systemd, as OnFailure= of login-root-jobs.service
- Restarts: never; it runs once per failure of its target
- Watched by: nobody: it is the alarm, nothing checks that the alarm ran
- Reports to: the journal, tag login-root-jobs-failed
- Channel: journal line from logger or echo (a pain call where the unit says so)
- Level does: journal only: no master-log level of its own

### login-root-jobs.service (unit)
- Does: Root login-alert jobs: copy sshd Accepted lines, snapshot WireGuard handshakes (claude-setup, #1862)
- Starts: login-root-jobs.timer
- Restarts: none; the timer starts the next run
- Watched by: login-root-jobs-failed.service (OnFailure=: a failed run raises it)
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### login-root-jobs.timer (unit)
- Does: Root login-alert jobs every 30 s (claude-setup, #1862)
- Starts: systemd, on schedule: every 30s
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: login-root-jobs.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### pain-heldout-replay.service (unit)
- Does: claude-setup pain held-out replay (weekly)
- Starts: pain-heldout-replay.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### pain-heldout-replay.timer (unit)
- Does: weekly claude-setup pain held-out replay
- Starts: systemd, on schedule: Sun 03:00
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: pain-heldout-replay.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### pain-report-reader.service (unit)
- Does: claude-setup pain report reader
- Starts: started on demand by systemd (see the unit file for the trigger)
- Restarts: none named
- Watched by: nobody named
- Reports to: /run/pain-report
- Channel: file
- Level does: none of its own

### pain-scorer.service (unit)
- Does: claude-setup pain scorer tick
- Starts: pain-scorer.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### pain-scorer.timer (unit)
- Does: claude-setup pain scorer hourly tick
- Starts: systemd, on schedule: hourly
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: pain-scorer.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### pain-spotcheck.service (unit)
- Does: claude-setup pain weekly spot-check pick
- Starts: pain-spotcheck.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### pain-spotcheck.timer (unit)
- Does: claude-setup pain weekly spot-check pick
- Starts: systemd, on schedule: Mon 03:00
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: pain-spotcheck.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### deadman-check.service (unit)
- Does: Deadman check: alert when pings or backups go stale
- Starts: deadman-check.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### deadman-check.timer (unit)
- Does: Run the deadman check every minute
- Starts: systemd, on schedule: every 1min
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: deadman-check.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### restore-preflight-failed.service (unit)
- Does: Tell a person that the restore preflight failed
- Starts: systemd, as OnFailure= of restore-preflight.service
- Restarts: never; it runs once per failure of its target
- Watched by: nobody: it is the alarm, nothing checks that the alarm ran
- Reports to: the journal, tag restore-preflight-failed
- Channel: journal line from logger or echo (a pain call where the unit says so)
- Level does: journal only: no master-log level of its own

### restore-preflight.service (unit)
- Does: Restore preflight: check clone, disk, backup, secrets (starts nothing)
- Starts: restore-preflight.timer
- Restarts: none; the timer starts the next run
- Watched by: restore-preflight-failed.service (OnFailure=: a failed run raises it)
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### restore-preflight.timer (unit)
- Does: Run the restore preflight once a day
- Starts: systemd, on schedule: daily
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: restore-preflight.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

### repair-run.service (unit)
- Does: Repair run: one claude -p run over the failed checks
- Starts: start-repair, after the watchdog sees 2 fails in a row (cap 4 a day)
- Restarts: never; the watchdog starts a new run on the next 2 fails, under repair.lock
- Watched by: the watchdog (it reads the result and hands off)
- Reports to: the repair handoff file
- Channel: file in the watchdog spool
- Level does: a repair is the answer to a level 2 alarm; it opens no card by itself

### watchdog.service (unit)
- Does: Watchdog: run the checks, start a repair run after 2 fails
- Starts: watchdog.timer
- Restarts: none; the timer starts the next run
- Watched by: nobody named: no OnFailure= and no *-failed unit
- Reports to: its journal; the tool it runs writes its own files
- Channel: journal (stdout and stderr of the run)
- Level does: none of its own

### watchdog.timer (unit)
- Does: Watchdog every 5 minutes
- Starts: systemd, on schedule: *:0/5
- Restarts: systemd re-arms it after each fire; a stopped timer stays stopped until boot or the installer starts it
- Watched by: watchdog.service (a failed run shows there); no check that the timer itself is still active is named here
- Reports to: nothing of its own: the run it starts reports
- Channel: none (the timer only starts the service)
- Level does: none of its own

## Clock jobs

### console-runner-prune (clock job)
- Does: prune old console-runner session dirs, once a day, as root. Runs start-console-session.sh prune for each consent profile the install copied under ...
- Starts: clock.timer, every 15 min, then the root clock tick (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: clock.service OnFailure= (clock-failed.service logs a journal error)
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: journal (logger, user.err) and the master log
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### free-specced-manager-cards (clock job)
- Does: hourly, hands open manager-label cards that have a Plan: line and no gsu, deploy or secret step to a worker (route-act relabel), at most 10 a run (#4110)
- Starts: clock.timer, every 15 min, then the user clock tick (every 4 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: clock.service OnFailure= (clock-failed.service logs a journal error)
- Reports to: the master log (a job.failed line on failure); route-act writes the card change
- Channel: journal (logger, user.err) and the master log
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### send-push-subs (clock job)
- Does: hourly retry of the push-subs.json copy to the VPS (was send-push-subs.timer). A run with no change sends nothing (modules/deadman/send-push-subs). ...
- Starts: clock.timer, every 15 min, then the root clock tick (every 4 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: clock.service OnFailure= (clock-failed.service logs a journal error)
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: journal (logger, user.err) and the master log
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### ship-backup (clock job)
- Does: ship a hub backup each tick, in the foreground. No --detach: clock.service is Type=oneshot and systemd kills leftover children when the tick exits. ...
- Starts: clock.timer, every 15 min, then the root clock tick (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: clock.service OnFailure= (clock-failed.service logs a journal error)
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: journal (logger, user.err) and the master log
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### alarm-agent (clock job)
- Does: L2 triage of watchdog alarms (#1180); was alarm-agent.timer (every 10 min). The clock ticks every 15 min, so every=1 now means 15 min, not 10. Dry ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### audit-manager-day (clock job)
- Does: daily read-only audit of the manager's work (#1156), 17:30 Chicago (tz in the json); was audit-manager-day.timer. Loads the private env file ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 17:30)
- Restarts: not restarted: the next due tick runs it again (timeout 600 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### brief-manager-pr (clock job)
- Does: the review agent briefs PRs that wait on the manager (#1183). Was brief-manager-pr.timer (5 min), then the 15-min lane; since #4073 the 1-min fast lane, every 5 min (decision 0247: a job others wait on). The pass runs as a transient unit (300 s, 2G cap).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s); a pass still running skips the tick
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### check-manager-session (clock job)
- Does: alarm when no manager Claude session runs (#304); was check-manager-session.timer (every 5 min, retired in #2619 with no runner). One tick is 15 min, ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### check-silent-parts (clock job)
- Does: daily check for parts that wrote no master-log line in 7 days; one level 2 guard.part-silent line per silent part. flock -n keeps two runs from ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 04:45)
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### ci-health (clock job)
- Does: the CI jobs (failure watcher, CI role agent, daily health report) under one lock. Was ci-health.timer (every 5 min); now every tick (15 min). ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### claude-sudo-audit-post (clock job)
- Does: post new gsu run audits to GitHub (retry; the path unit still posts at once on a new audit). Was claude-sudo-audit-post.timer (hourly); now every 4 ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 4 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### claude-watch-gsu-runs (clock job)
- Does: queue failed gsu runs for Claude (watch-gsu-runs.py). The run log is read once per tick (15 min), no longer every minute: see decision 0196.
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### clean-own-tmp (clock job)
- Does: delete this account's own old /tmp and /var/tmp entries, once a day.
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 03:00)
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### close-recovered-ci-cards (clock job)
- Does: the CI role finishes its own infra and flake cards once the job passed 3 times on main since (close-recovered-ci-cards.py), every hour.
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 4 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### dry-run-reminder (clock job)
- Does: file "Dry run over" cards for ended dry runs (tools/dry-run-reminder due), once a day. Needs the claude account's gh login, so it lives here.
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 09:00)
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### finish-deploy-requests (clock job)
- Does: after a good apply run, move request cards to Verify (tools/finish-deploy-requests --latest). flock -n: a run still going makes this tick exit 0 at ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### github-review (clock job)
- Does: queue the deep GitHub review as ONE secretary item (secretary review-due); was github-review.timer.
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 24 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### import-maintenance-failures (clock job)
- Does: hourly, copies the root runner's journal lines "maintenance.failed job NAME exit N" (tag claude-maint, UID 0 only) into the master log as ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 4 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 30 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### journal-flag-waits (clock job)
- Does: journals worker FLAGs as manager_wait / manager_done hub rows for the meter of #4067 (tools/journal-flag-waits, #4378)
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 10 s); a refused row is retried next run
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### label-issue-types (clock job)
- Does: type labels for new issues, every 4th tick (about hourly; was label-issue-types.timer, 780). Add-only, never removes a label. ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 4 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### manager-reminders (clock job)
- Does: file manager reminder cards that are due (tools/file-manager-reminders). A tick that is not due does nothing.
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### master-log-baseline (clock job)
- Does: daily shadow run of tools/master-log-baseline. Shadow only: the tool never writes the master log, raises pain or opens cards; would-flags go to ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 04:00)
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### pain-diagnose (clock job)
- Does: hand the oldest `diagnosing` pain case to diagnose.process (one claude -p run, sensor re-check, close or escalate), at most 4 runs a UTC day (hub ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### post-p0-action-log (clock job)
- Does: posts the P0 action rows the manager logged (tools/log-p0-action) as one comment on the manager-only P0 log card (#4498)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-fast runs this launcher every 15 min; it starts a detached unit (60 s cap)
- Restarts: not restarted: the next tick posts the rows still unposted
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: the P0 log card (one comment per run with new rows)
- Channel: board comment via tools/secretary say
- Level does: none of its own

### check-p0-log (clock job)
- Does: while a P0 is on and the manager logged no action row on the P0 log card in 24 h, writes one rule:p0-log line to manager-rules.log (#4498)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this (daily at 06:45 host time; timeout 60 s)
- Restarts: not restarted: the next due tick runs it again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: manager-rules.log, read by the office watchdog as a manager rule break
- Channel: manager-rules.log file, counted by check-office
- Level does: none of its own

### sort-pending-approval-close (clock job)
- Does: sorts the Pending approval cards and closes superseded ones through board drop, naming the newer card (#4837, RCA 0204)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-fast runs this launcher hourly (every 60 x 1 min; timeout 10 s); it starts a detached unit (300 s cap)
- Restarts: not restarted: the next due tick runs it again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: the board (a drop comment naming the newer card)
- Channel: board drop via tools/board
- Level does: none of its own

### pain-rca-check (clock job)
- Does: hand each pain case fingerprint seen in the last 7 days to rca_card.check, so 3 cases of one fingerprint get one RCA card. Live (a board card) only ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### post-daily-briefing (clock job)
- Does: post the daily briefing, once a day at 10:00 Chicago time (tz in the json).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 10:00)
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### post-assign-progress (clock job)
- Does: post one short progress post a day on the assign card, at 10:15 Chicago time (tz in the json); counts VPS setup cards (RCA 0087, decision 0290).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 10:15)
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### predict-merged-prs (clock job)
- Does: daily, builds the merged_prs series (merged cards per day, each card once) from the master log and runs modules/pain/predict.py: one ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 05:00)
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### qa-notes (clock job)
- Does: post the 24 h QA status notes (#1076). Was qa-notes.timer (every 10 min); now every 15 min (one clock tick). The tool skips unless its last run is >= ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### weekly-deep-review (clock job)
- Does: on Sunday (03:30, the job checks the weekday itself) freeze a rc tag of origin/main and start tools/run-deep-review as a transient user unit; it files one Parked by-claude card per finding (#3968)
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs runs this daily at 03:30; it returns at once
- Restarts: not restarted: the next Sunday runs it again (timeout 60 s for the launcher; flock -n stops a second review)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); run-deep-review writes its own cards and audit file
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### queue-ask (clock job)
- Does: stage the gsu plan and keep ONE ask for the Pending approval cards. Was queue-ask.timer (10 min); now each cleanups run (15 min). Needs the claude ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 240 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### red-scenario-check (clock job)
- Does: daily run of every harness scenario (tests/harness/run-all-scenarios); one pain signal (kind scenario_red) per red scenario. CI runs a scenario only ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 05:15)
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### render-private-wiki (clock job)
- Does: re-render the private wiki copy for the web app every 30 min (#69); was render-private-wiki.timer.
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 2 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 30 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### role-agent-planner (clock job)
- Does: the planner role agent tops up the worker backlog from plans (refill-backlog-from-plans.py, #999), every 30 min. Was role-agent-planner.timer. Runs ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 2 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### root-copy-drift (clock job)
- Does: daily root-copy drift check. Runs modules/monitoring/root-copy-drift/check-root-copy-drift (read-only) and, when files lag origin/main, writes one ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 05:00)
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### save-personal-configs (clock job)
- Does: snapshot personal Claude configs to the private repo, once a day at 00:00 (system zone), like the old save-personal-configs.timer (OnCalendar=daily). ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 00:00)
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### snap-live-app (clock job)
- Does: live-app UX snapshot, due check every 30 min (#647); was snap-live-app.timer. The tool decides if a snap is due. Exit 3 = skipped (no browser, low ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 2 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### social-secretary-today (clock job)
- Does: build the social secretary Today list, once a day at 05:00 Chicago time (tz in the json). Env (NOTES_DIR, STATE_DIR) comes from the same file the old ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 05:00)
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### summarize-held-card-topics (clock job)
- Does: every 30 min posts a short topic summary of the manager's new transcript lines on the card its task line names (#4656)
- Starts: the fast lane (clock-user-fast) launches it every 30 min as a transient unit (120 s cap)
- Restarts: not restarted: the next run reads from the saved mark
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts
- Reports to: tools/secretary say (voice L4 service); nothing new -> no post
- Channel: card comment on GitHub
- Level does: level 2 posts the summary; none at level 0

### sweep-needs-you (clock job)
- Does: the needs-you sweep, every tick = every 15 min (#1442, was hourly). Replaces sweep-needs-you.timer. Loads the comms-app.env values (e.g. COMMS_REPO) ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 1 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 30 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### sync-worker-rules (clock job)
- Does: copy my global rules to each local worker (claude2-9) when they differ, hourly. Env (tests): SYNC_WORKERS (words, default getent claude2-9), ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 4 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 90 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### ux-walk (clock job)
- Does: file the weekly UX walk card, Mondays after 09:00 Chicago time. The clock fires daily at 09:00 (tz in the json); the weekday check below keeps it to ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 09:00)
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### ux-walk-trigger (clock job)
- Does: start the UX walker when an entry waits and the cooldown allows (#1057); was ux-walk-trigger.timer (hourly). every=4 in the json = 4 ticks of 15 min ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 4 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 300 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### tend-wiki-daily-prs (clock job)
- Does: hourly find open wiki-daily-* PRs; close one over 24 h old with a reason, rebase one that is behind main or conflicting and force-push with lease, close it if the rebase stops (#4329, RCA 0095).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (every 4 tick(s))
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### update-wiki-daily (clock job)
- Does: once a day (22:30 Chicago) find the PRs merged that day, name the wiki pages they touch, and start one claude -p run that updates only those pages in one PR (#3967); nothing to change means no PR.
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 22:30)
- Restarts: not restarted: the next due tick runs it again (timeout 60 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### verify-master-log-chain (clock job)
- Does: daily check of the master log hash chain. master-log verify clean -> write nothing. Broken -> one guard.chain_broken line (level 3) naming the first ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-jobs (every 15 min) runs this (daily at 04:30)
- Restarts: not restarted: the next due tick runs it again (timeout 120 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days with no master-log line
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### board-follow (clock job)
- Does: the board follower, one pass board -> hub; was board-follow.timer (every 5 min, #2268).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### claude-flow (clock job)
- Does: flow line, one row to flow.jsonl plus the alarm actions. Runs in the fast lane (1 minute ticks, decision 0198), every 5 ticks. Was claude-flow.timer. ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### claude-route-now (clock job)
- Does: route the next card soon after a worker run ends (tools/route-if-run-ended, #1464). Loads the same switches as the old claude-route-now.service ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 1 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### deadline-tick (clock job)
- Does: deadline and approval push alerts (deadline_push.py tick, #1730); was deadline-tick.timer. Reads the claude account's STATE_DIR, so it lives here. ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 3 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### emit-stuck-card-lines (clock job)
- Does: hourly (fast lane, every 60 min), writes a master-log card.stuck line for each card in Now for over 12 h with no card or PR change ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 60 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### retest-refused-done (clock job)
- Does: every minute (fast lane), re-runs the check of a refused DONE ALREADY on a "P1 health: NAME failing" card once; passes go to verify, fails and missing checks go back to worker-ok with a note ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 1 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); a note on the card and a retested row in worker-flags.jsonl
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### follow-hub-events-to-master-log (clock job)
- Does: every 2 min (fast lane) copies new hub events into the master log (tools/follow-hub-events-to-master-log; cursor keeps each event once). flock -n ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 2 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 20 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### forward-browser-log (clock job)
- Does: copy the browser action log to the host (forward-browser-log.sh, #892), one copy per minute. Exit 1 = tamper alarm: the health check ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 1 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 50 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### p0-card-events (clock job)
- Does: one note on the P0 card when a p0-of-N card closes or needs the user. A 10 s launcher: the 15-min lane budget is full, so the pass (gh and secretary ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 15 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### pain-restarts (clock job)
- Does: apply pain restart requests, fill the sensor inputs, run the detectors, write readings, every minute. Replaces the pain-restarts timer drafts ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 1 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### phase5-builds-tick (clock job)
- Does: the builds shadow tick; was phase5-builds-tick.timer (every 5 min, #2164).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### phase5-export-events (clock job)
- Does: the phase 5 events export; was phase5-export-events.timer (every 5 min, #2159).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### phase5-planner-tick (clock job)
- Does: the planner shadow tick; was phase5-planner-tick.timer (every 10 min, #2166).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 10 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### phase5-planner-would-file (clock job)
- Does: makes the planner would-file each minute in shadow, then checks the planner inputs.
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 1 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### phase5-replies-new-tick (clock job)
- Does: the replies tick under new; the wrapper checks the switch (PAIR - = no shadow gate).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### phase5-review-new-tick (clock job)
- Does: the review tick under new; the wrapper checks the switch (PAIR - = no shadow gate).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### phase5-review-tick (clock job)
- Does: the review shadow tick; was phase5-review-tick.timer (every 5 min, #2163).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### phase5-shadow-tick (clock job)
- Does: the replies shadow tick; was phase5-shadow-tick.timer (every 5 min, #2150).
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### planner-run (clock job)
- Does: the planner run drafts P0 cards when workers starve (start-planner-run --p0 1728). Was planner-run.timer (every 5 min, a draft never installed); now ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 1 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### run-health-checks (clock job)
- Does: the health checks (run-health-checks.py, #224); was run-health-checks.timer, every minute, so it lives in the 1-min fast lane. One run can last up to ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 1 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### run-master-log-rules (clock job)
- Does: every 5 min (fast lane), run modules/pain/apply-master-log-rules on the master log, so level 2-4 lines become pain (tools/pain-raise). ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### secretary (clock job)
- Does: collect new user issues/comments and relay queued replies, about every 2 min. Was secretary.timer. Needs the claude account's HOME, board.env and gh. ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 2 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### task-line-writer (clock job)
- Does: set the task line from the manager's transcript (Haiku, only when it changed). Was task-line-writer.timer (5 min); now the fast lane (1-min tick, ...
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher where it starts a transient unit
- Restarts: not restarted: the next due tick runs it again (timeout 10 s)
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); the detached-result failure log; check-silent-parts after 7 days of silence
- Reports to: the master log (a job.failed line on failure); the tool it runs writes its own files
- Channel: master log spool, then hub import as a pain signal (level 2+); journal of cleanups
- Level does: level 1 is a note in the master log; level 2 adds a pain signal; level 3 adds a P2 card (master-log plan, section 3)

### weekly-file-organizer (clock job)
- Does: on Saturday files one worker-ok card per project in wiki/inventory/projects.md; each worker run writes an OLD NEW move plan, passes tools/check-move-references and opens one PR per folder (#3973)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this daily at 04:30 (timeout 60 s); it exits at once on other days
- Restarts: not restarted: the next Saturday runs it again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: tools/board (one worker-ok card per project)
- Channel: board cards in Queued
- Level does: no level; it only files cards

### weekly-timing-review (clock job)
- Does: on Wednesdays files one card per top slow spot (max 3) from the measure-* tools, with its numbers (#3969)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this daily at 04:15 (timeout 60 s); it exits at once on other days
- Restarts: not restarted: the next day's run tries again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: tools/board (one worker-ok card per slow spot)
- Channel: board cards in Queued
- Level does: no level; it only files cards

### weekly-rca-review (clock job)
- Does: on Tuesdays reviews new or edited RCAs and files a Parked card per missing check (#4025)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this daily at 05:00 (timeout 60 s); it starts tools/run-rca-review as a transient unit and exits at once on other days
- Restarts: not restarted: the next week's run tries again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: tools/board (Parked cards)
- Channel: board cards in Parked
- Level does: no level; it only files cards

### weekly-refactor-review (clock job)
- Does: on Fridays files one card per repeated-code spot (max 3) found in tools/ and modules/, naming every copy (#3982)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this daily at 04:30 (timeout 60 s); it exits at once on other days
- Restarts: not restarted: the next day's run tries again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: tools/board (one worker-ok card per spot)
- Channel: board cards in Queued
- Level does: no level; it only files cards

### file-delegate-cards (clock job)
- Does: files each pending full-spec delegate as one Queued card by running tools/file-delegate-cards --clock: at most 5 adds, 60 s, keys under 24 h, one board read per run (#4864, decision 0343)
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher that starts its own transient unit (flock -n, 200 s cap)
- Restarts: not restarted: the next due tick runs it again; a run still holding the lock skips the tick
- Watched by: the delegate ledger's 60 min alarm (fresh keys only); a failed lookup exits 1 and adds nothing (fail closed)
- Reports to: its run line "run: added A found F folded D old O capped C waits W"; new cards on the board; dead keys in the delegate ledger
- Channel: none to the hub; the log and the board
- Level does: no levels: a key older than 24 h is counted and left to the planner

## Parts

### hub (part)
- Does: the task, lease and journal store; the one place cards, leases and events meet
- Starts: claude-hub.service (systemd user manager)
- Restarts: systemd, Restart=always
- Watched by: the clock tick (clock-failed.service when the hub is down); the deadman ping
- Reports to: the hub journal and database
- Channel: Unix socket (clients); journal
- Level does: imports master-log level 2+ lines as pain signals

### router (part)
- Does: routes the next card to a free worker, starts the run, sends red CI and conflicts back as fix runs (tools/route-cards-to-workers, route-start, route-if-run-ended)
- Starts: claude-wake.service every 2 min, and the claude-route-now clock job right after a run ends
- Restarts: a pass cut at its cap is redone by the next wake run or the next minute; the lock routes.db.lock keeps passes from overlapping
- Watched by: the health checks; the cut-pass note in the master log (a cut pass is not a failure, #3584)
- Reports to: routes.db, the card (comment and label state), the worker process
- Channel: gh (GitHub board), local process start
- Level does: a stuck card (12 h in Now with no card or PR line) is a level 2 card.stuck line (emit-stuck-card-lines)

### planner (part)
- Does: drafts P0 cards when workers starve (start-planner-run --p0 1728) and tops up the backlog from plans
- Starts: the planner-run clock job every minute (a detached transient unit under flock), role-agent-planner every 30 min
- Restarts: not restarted: the next minute starts a new draft unless one still runs or nothing new came in
- Watched by: the transient unit's RuntimeMaxSec and the failure log of the detached launcher; the planner shadow checks (phase5-planner-would-file)
- Reports to: new cards on the board (P0 drafts)
- Channel: gh (GitHub board)
- Level does: a draft is a card, not a level: level 3 and 4 cards come only from master-log rules

### secretary (part)
- Does: collects new user issues and comments and relays queued replies; keeps the open-ask list capped
- Starts: the secretary clock job about every 2 min (a transient unit with RuntimeMaxSec 110)
- Restarts: not restarted: the next due tick starts a new pass; a pass still running is skipped
- Watched by: cleanups-failed (pain call) for the launcher; check-silent-parts for a quiet part
- Reports to: the card thread and the private board (tools/secretary)
- Channel: gh; the phone app (comms-app) for the user
- Level does: a failed pass is a pain call from cleanups-failed; the pain responder tells the user at most 3 times a day

### merge sweep (part)
- Does: retargets stacked PRs and merges green worker PRs (route-merge-green-prs under merge.lock)
- Starts: claude-merge-sweep.timer every 2 min (off unless MERGE_SWEEP_ENABLED=1)
- Restarts: none; the timer runs it again in 2 min; a lock held means a skip
- Watched by: check-main-red after the sweep (MAIN_RED_CMD); nobody named for the sweep run itself
- Reports to: the PR (merge) and the card
- Channel: gh
- Level does: a red main raises a card; the sweep itself has no level

### watchdog (part)
- Does: runs the checks every 5 min; two fails in a row start a repair run (cap 4 a day)
- Starts: watchdog.timer every 5 min (watchdog.service)
- Restarts: none; the timer runs it again; the repair run is started by start-repair under repair.lock
- Watched by: the deadman (the outer check)
- Reports to: the repair spool and the alarm agent (alarm-agent clock job: L2 triage)
- Channel: journal; file spool; the alarm path
- Level does: a repair run answers a level 2 alarm

### deadman (part)
- Does: alerts when pings or backups go stale: deadman-ping on the main host, deadman-record on the VPS, deadman-check every minute
- Starts: deadman-check.timer every minute; deadman-ping from the main host
- Restarts: none; the next minute runs it again; one alert per outage, a failed channel is retried next run
- Watched by: the VPS side beats and the GitHub beat comments (group-beat, github-beat, scheduled check opens an alert issue)
- Reports to: the person, by every channel
- Channel: file, webpush, github issue, hc (modules/deadman/channels.py)
- Level does: the last line of defence: it alerts a person directly, not through the master log

### claude2 (part)
- Does: a worker account: one claude -p run on one card, then a PR
- Starts: the router (route-start WORKER CARD)
- Restarts: not restarted by itself; the router starts a fix or wake run when CI is red, a conflict shows or the run ends early
- Watched by: the router (route-if-run-ended, orphan reaper in the merge sweep); the manager reviews every PR
- Reports to: the PR (title with the card number), the PR body, a comment on the PR
- Channel: gh
- Level does: a red CI check sends a fix run (at most 2); nothing goes to the master log level scale

### claude3 (part)
- Does: a worker account: one claude -p run on one card, then a PR
- Starts: the router (route-start WORKER CARD)
- Restarts: not restarted by itself; the router starts a fix or wake run when CI is red, a conflict shows or the run ends early
- Watched by: the router (route-if-run-ended, orphan reaper in the merge sweep); the manager reviews every PR
- Reports to: the PR (title with the card number), the PR body, a comment on the PR
- Channel: gh
- Level does: a red CI check sends a fix run (at most 2); nothing goes to the master log level scale

### claude4 (part)
- Does: a worker account: one claude -p run on one card, then a PR
- Starts: the router (route-start WORKER CARD)
- Restarts: not restarted by itself; the router starts a fix or wake run when CI is red, a conflict shows or the run ends early
- Watched by: the router (route-if-run-ended, orphan reaper in the merge sweep); the manager reviews every PR
- Reports to: the PR (title with the card number), the PR body, a comment on the PR
- Channel: gh
- Level does: a red CI check sends a fix run (at most 2); nothing goes to the master log level scale

### claude5 (part)
- Does: a worker account: one claude -p run on one card, then a PR
- Starts: the router (route-start WORKER CARD)
- Restarts: not restarted by itself; the router starts a fix or wake run when CI is red, a conflict shows or the run ends early
- Watched by: the router (route-if-run-ended, orphan reaper in the merge sweep); the manager reviews every PR
- Reports to: the PR (title with the card number), the PR body, a comment on the PR
- Channel: gh
- Level does: a red CI check sends a fix run (at most 2); nothing goes to the master log level scale

### claude6 (part)
- Does: a worker account: one claude -p run on one card, then a PR
- Starts: the router (route-start WORKER CARD)
- Restarts: not restarted by itself; the router starts a fix or wake run when CI is red, a conflict shows or the run ends early
- Watched by: the router (route-if-run-ended, orphan reaper in the merge sweep); the manager reviews every PR
- Reports to: the PR (title with the card number), the PR body, a comment on the PR
- Channel: gh
- Level does: a red CI check sends a fix run (at most 2); nothing goes to the master log level scale

### receptionist (part)
- Does: answers the user's chat messages in the phone app: one read-only claude -p run per message (Read, Grep, Glob only), routes requests to the board
- Starts: comms-app.service (serve-comms-app.py starts one run per chat message in a memory-capped scope)
- Restarts: not restarted: the next chat message starts a new run; the unit restarts the app (Restart=always)
- Watched by: the comms-app unit; the run timeout and MemoryMax of its scope
- Reports to: the chat reply in the app; a routed request becomes a card
- Channel: the phone app (comms-app); gh for routed requests
- Level does: no level; limits are in wiki/howto/receptionist-rules.md

## Overlap list

Parts that do the same work or watch the same thing twice:

- claude-wake.service and the claude-route-now clock job both run the router; the lock routes.db.lock keeps them apart.
- The merge sweep holds copies of seven wake steps (queue check, orphan reaper, env lint, board snapshot, board lint and more) that stay in wake-idle-claude.sh until each flag is live (#2813).
- send-push-subs exists twice: send-push-subs.service (path unit) and the send-push-subs clock job (hourly retry).
- clock-failed.service and the cleanups-failed.service pain call are two alarms for a failed clock lane; a root job failure shows only in the first.
- The phase5 shadow ticks and the phase5 new ticks (replies, review) run the same area twice during the move.
- check-silent-parts (7 days of silence), the master-log baseline (gone quiet in 2 h) and the health checks all watch for a part that stopped.
- The deadman and the watchdog both alert a person; the deadman is the outer one.

## Gap list

Parts watched only by themselves or by nothing named. Each line is a candidate for a watcher card:

- claude-merge-sweep.service: nothing watches a failed run.
- claude-merge-sweep.timer: a timer that stops is noticed by no named watcher.
- claude-wake.service: nothing watches a failed run.
- claude-wake.timer: a timer that stops is noticed by no named watcher.
- claude-work.service: nothing watches a failed run.
- claude-work.timer: a timer that stops is noticed by no named watcher.
- deploy-main.service: nothing watches a failed run.
- deploy-main.timer: a timer that stops is noticed by no named watcher.
- weekly-report-failed.service: the alarm unit itself has no watcher.
- weekly-report.timer: a timer that stops is noticed by no named watcher.
- clock-failed.service: the alarm unit itself has no watcher.
- clock.timer: a timer that stops is noticed by no named watcher.
- comms-app-dev.service: dev copy: no named watcher.
- send-push-subs.service: overlaps the send-push-subs clock job; no watcher.
- cleanups-failed.service: the alarm unit itself has no watcher.
- cleanups.timer: a timer that stops is noticed by no named watcher.
- send-heartbeat.service: nothing watches a failed run.
- send-heartbeat.timer: a timer that stops is noticed by no named watcher.
- security-checks-failed.service: the alarm unit itself has no watcher.
- security-checks.timer: a timer that stops is noticed by no named watcher.
- claude-guard-root-scan.service: nothing watches a failed run.
- claude-guard-root-scan.timer: a timer that stops is noticed by no named watcher.
- login-alerts-failed.service: the alarm unit itself has no watcher.
- login-alerts.timer: a timer that stops is noticed by no named watcher.
- login-root-jobs-failed.service: the alarm unit itself has no watcher.
- login-root-jobs.timer: a timer that stops is noticed by no named watcher.
- pain-heldout-replay.service: nothing watches a failed run.
- pain-heldout-replay.timer: a timer that stops is noticed by no named watcher.
- pain-report-reader.service: no named starter-watcher chain.
- pain-scorer.service: nothing watches a failed run.
- pain-scorer.timer: a timer that stops is noticed by no named watcher.
- pain-spotcheck.service: nothing watches a failed run.
- pain-spotcheck.timer: a timer that stops is noticed by no named watcher.
- deadman-check.service: nothing watches a failed run.
- deadman-check.timer: a timer that stops is noticed by no named watcher.
- restore-preflight-failed.service: the alarm unit itself has no watcher.
- restore-preflight.timer: a timer that stops is noticed by no named watcher.
- watchdog.service: nothing watches a failed run.
- watchdog.timer: a timer that stops is noticed by no named watcher.
- check-silent-parts: the daily silent-part check is watched by nothing but itself (flock -n, no check that it ran).
- run-health-checks: the health-check runner watches others; no named part checks that it ran.
- claude-route-now: a pass cut at its cap exits 0 by design, so a router that never finishes is seen only by the health checks.

### sticky-note-case-watch (clock job)
- Does: answers each open sticky note linked to a case with the first human comment on that case newer than the note, once (#4017)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this every 15 min (one tick, timeout 60 s, 15 s per gh call)
- Restarts: not restarted: the next tick runs it again; an unreadable case is retried then
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); a failed run raises clock-job-failed
- Reports to: the note itself (the app shows the answer) and one cleanups journal line, or NOTE_POST_CMD if set
- Channel: notes chain file in the state dir; journal line
- Level does: none: it answers, it raises no pain

### sticky-note-pain (clock job)
- Does: raises a pain signal (kind sticky_note_open) for each sticky note open more than 1 h with no answer (#3943)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this every 15 min (one tick, timeout 10 s)
- Restarts: not restarted: the next tick runs it again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: tools/pain-raise (only with PAIN_RAISE=1; otherwise a "would raise" line)
- Channel: pain signal to the hub, level 2
- Level does: level 2 adds a pain signal; an answered note stops it

### check-rca-proof (clock job)
- Does: runs the Check: line of each RCA page one hour after it landed in git; one alert per failing RCA (#4882)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this daily (timeout 300 s)
- Restarts: not restarted: the next day's run tries again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: tools/pain-raise (alerts again only after a pass and a later fail)
- Channel: pain signal to the hub
- Level does: a failing Check files an alert; a passing one files none

### check-org-chart-live (clock job)
- Does: lists running user units, timers, cron lines and claude processes that this page does not name; one level 2 pain signal per unknown part (#4420)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this daily at 05:30 (timeout 60 s)
- Restarts: not restarted: the next day's run tries again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: tools/pain-raise (key per part, so a repeat stores once)
- Channel: pain signal to the hub, level 2
- Level does: level 2 adds a pain signal; none at level 0

### check-hot-append-files (clock job)
- Does: raises one pain signal (kind hot_append_file) for a file that 8 or more commits on main changed in 48 h, all append-only (#4128)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this daily at 05:15 (timeout 120 s)
- Restarts: not restarted: the next day's run tries again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: tools/pain-raise (only with PAIN_RAISE=1; otherwise a "would raise" line)
- Channel: pain signal to the hub, level 2
- Level does: level 2 adds a pain signal; none at level 0

### check-clock-lane-room (clock job)
- Does: once a day measures both clock lanes' worst-tick budget and raises one pain signal (kind clock_lane_full) for a lane over 90% (#4966)
- Starts: the fast clock lane (clock-user-fast) runs this every 96 ticks, once a day (timeout 10 s)
- Restarts: not restarted: the next day tries again
- Watched by: the clock fast lane failure log; check-silent-parts after 7 days of silence
- Reports to: tools/pain-raise (key per lane, so a repeat stores once)
- Channel: pain signal to the hub, level 2
- Level does: level 2 adds a pain signal; none at level 0

### check-delegate-late (clock job)
- Does: raises one pain signal (kind delegate_pending_late) for a delegate pending over 60 min, logs a daily summary (#4863)
- Starts: the fast clock lane (clock-user-fast) runs this every 15 min (timeout 10 s)
- Restarts: not restarted: the next tick tries again
- Watched by: the clock fast lane failure log; check-silent-parts after 7 days of silence
- Reports to: tools/pain-raise (key per delegate, so a repeat stores once)
- Channel: pain signal to the hub, level 2
- Level does: level 2 adds a pain signal; none at level 0

### write-hand-chores-fact (clock job)
- Does: saves the manager's daily hand-work count as one line for the session facts (#4688, RCA 0165)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this daily at 06:00 (timeout 120 s)
- Restarts: not restarted: the next day's run tries again; a failed count keeps yesterday's line
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); show-session-facts marks the line STALE after 36 h
- Reports to: the state file hand-chores.fact, read by show-session-facts.sh
- Channel: session facts line
- Level does: level 2 adds the count line; none at level 0

### detect-manager-wait (clock job)
- Does: raises one pain signal per manager wait that lasts over MANAGER_WAIT_LONG_MIN (#4362)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this every tick (timeout 30 s)
- Restarts: not restarted: the next tick runs it again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts
- Reports to: the pain hub (one signal per subject); exit 2 is mapped to 0
- Channel: pain signal
- Level does: raises at the pain level of its kind; none when no wait is long

### check-sudo-log-span (clock job)
- Does: once a day checks that the sudo.log copies cover at least 24 h, and writes a level 2 master-log line when they cover less (#4352)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this every 96 ticks, about daily (timeout 300 s)
- Restarts: not restarted: the next day's run tries again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: the master log (a level 2 line); the job exits 0 on a short span so the clock raises no second pain
- Channel: master-log line
- Level does: level 2 writes the line; none at level 0

### weekly-token-budget-review (clock job)
- Does: on Mondays prints top token spenders and the weekly-limit percent, and files one card per waste sign (max 3) with its measured saving (#4008)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this daily at 05:30 (timeout 120 s); it exits at once on other days
- Restarts: not restarted: the next day's run tries again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: tools/board (one worker-ok card per waste sign)
- Channel: board cards in Queued
- Level does: no level; it only files cards

### file-quickstart-bump-card (clock job)
- Does: when the customer quickstart pin lags main, files one card "Customer quickstart pin: bump to main" (#4412)
- Starts: cleanups.timer runs run-cleanups.sh, whose job clock-user-jobs runs this daily at 05:10 (timeout 120 s)
- Restarts: not restarted: the next day's run tries again
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); check-silent-parts after 7 days of silence
- Reports to: tools/board (one worker-ok card)
- Channel: board cards in Queued
- Level does: no level; it only files cards

### drain-delegate-backlog (clock job)
- Does: takes the 5 oldest delegate-backlog keys the filer skips (drafts, full specs over 24 h with no card); marks dead ones, logs carded ones, promotes the rest to a new full-spec delegate (#4880)
- Starts: cleanups.timer (every minute) runs run-cleanups.sh, whose job clock-user-fast (every minute) runs this (every 5 tick(s)); a 10 s launcher
- Restarts: not restarted: the next run in 5 min tries again; it changes nothing when the board read fails
- Watched by: cleanups.service OnFailure= (cleanups-failed.service, a pain call); delegate-ledger --summary shows "BACKLOG GROWING" when the count rises
- Reports to: its own log; the promoted delegate is carded by the existing filer
- Channel: delegate entries (the filer then files board cards)
- Level does: no level; it only promotes backlog keys

## What the test checks and what it cannot see

Two checks guard this page, in plain words.

The test (tests/test_agent_org_chart.sh) reads the repo. It finds every unit file and clock job under modules/ and asks the page for an entry. The named parts are not a list kept in the test: tools/check-org-chart-live --named gives the core parts (hub, router, planner, secretary, merge sweep, watchdog, deadman, receptionist) and the workers from the roster file (ROUTE_ROSTER, default ~/.config/claude-setup/workers; without one, the default worker list in that tool). Remove one entry and the test fails. It also checks that each entry has all seven fields and that no code line is wider than 38 columns.

The live sensor (tools/check-org-chart-live, run daily by the clock job check-org-chart-live) looks at the running host: user units and timers, the user's cron lines, and claude processes. Each one the page does not name becomes one board item (a level 2 pain signal, once per part). A claude process is accepted when its user is a roster worker, a person is at its terminal, or it runs under a charted unit (or the comms app, for the receptionist).

What neither can see:
- Another host: run the sensor there too (the clock job does, where the clock is installed).
- System-level units and root cron: the sensor looks at the user's own.
- A part that ran and stopped between two runs.
- A part that hides under a name the page already uses, or whose entry text is wrong: the test checks that an entry exists with its fields, not that the words are true.
- A part that is new in code but has no unit, job or process yet.
