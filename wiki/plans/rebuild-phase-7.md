# Plan: rebuild Phase 7 (restore on the VPS) (#1795)
<!-- Index: Rebuild Phase 7 sub-plan || decided (0161), backup to the VPS, restore drill, third watcher; part of #1728 -->
Topics: deploy-and-services testing

Status: decided, 2026-12-21: the manager accepted it on #1728 (#1798); the open choices are in decision 0161 (wiki/decisions/0161-phase7-second-channel-and-vps-key.md). Its cards come from the P0 split of #1728 (p0-of-1728), so the planner does not file them again. Built: restore drill, harness, VPS how-to, exit report ../reports/rebuild-phase-7.md (#1846, #1851, #1928). Partly: X6, the real drill, is left. Waiting on: the manager.

Sub-plan for Phase 7 of wiki/plans/rebuild-master-plan.md (plain text: that plan is not on main yet, PR 1547). It follows that plan's sections 6.1, 6.7, 9 and 16. Part of #1728. It builds on Phase 1 (wiki/plans/rebuild-phase-1.md, the hub and its online backup) and Phase 2 (wiki/plans/rebuild-phase-2.md, clock, deadman, watchdog). Nothing here changes the live system: installing anything on either host is a manager step (gsu run, VPS access), listed at the end.

## Scope and exit (from the master plan, verbatim)

> Phase 7, restore on the VPS (2 days, beside Phase 5). Exit: with the main host stopped, the VPS alerts within 35 min, and a restore drill brings the hub back on the VPS within 60 min of the alert.

Honest limit (master section 9): this is an alert plus a tested restore, not automatic failover. The VPS never takes over by itself, so there is never a second writer. A person (or the manager, on the alert) starts the restore. Loss: at most one tick (15 min) of data. Phase 8 (epoch fence, promotion runbook) is planned only after this drill works.

## Design

### Choices that are still open (decided on #1728 by 2026-12-21 18:00 CST)

Two choices are open. The design below works with either answer; this table names what each answer changes.

| open choice | options | steps that change |
|-------------|---------|-------------------|
| deadman second channel | ntfy (phase 2 recommends), email, Telegram | step 4 (alert text and the drill's "alert seen" check), step 6 (live alert test) |
| where the VPS gets its key | a: key file on the VPS disk, mode 0600; b: key held by the main host and passed per call; c: a separate key per job | step 1 (what the pull or push key can do), step 5 (the restore unit's secret path), step 6 |

Default if the manager has not decided by the date: ntfy, and key (a) with a forced-command key per job (the Phase 2 pattern). Both are only defaults inside this document; nothing is built on them before the decision.

### 1. What reaches the VPS, how often, how it is checked

One thing: the hub's SQLite file, as a consistent copy, plus a small manifest. Code and the wiki are in git, so the VPS gets them by `git clone` and needs no backup of them. The clock's local mirror is derived from the hub and is not copied.

- What: `modules/hub/backup.py` (Phase 1 step 6) writes the copy with the SQLite online backup API (sqlite.org/backup.html), then runs `PRAGMA integrity_check` on the copy. Phase 7 adds `modules/restore/ship-backup`, which calls it and writes `hub-TICK.db` plus `hub-TICK.json`: last event id, SHA-256 of the copy, size, schema version, hub time, and the git commit of the code.
- How often: once per good clock tick (every 15 min), called by the tick after `deadman-ping ok`. A failed backup does not stop the tick, but it sends `deadman-ping fail`-like notice as pain, and the missing copy ages out (see check below).
- How it travels: ssh with a forced-command key to a fixed receiver on the VPS, `modules/restore/receive-backup` (same pattern as `deadman-record`, Phase 2 section 4: `command=...,restrict`, so a stolen key can only store a backup). The copy is sent with the manifest, compressed. The receiver writes to a temp name, checks the SHA-256 against the manifest, runs `integrity_check` on the copy itself (on the VPS, not trusting the sender), compares the event id with the manifest, and only then renames it into place. Any failure keeps the old copy and records a `receive-failed` line.
- Retention: the last 8 copies (2 h), plus one per day for 7 days. The receiver prunes after a verified rename, never before. Size is small today (the master plan's hub is a few MB); step 1 measures it and writes the number into the README, with a disk guard on the VPS (refuse and alert at 80% disk).
- The check that the copy is good: the receiver's three checks above, plus a daily `restore-verify` on the VPS that opens the newest copy read-only and runs the contract read routes against it (Phase 1's `test_backup_restore.sh` idea). The deadman reads `backup-ok` (time of the last verified copy) next to `last-ping`: a backup older than 35 min raises the same alert as a missing ping, text "backup stale", so a hub that ticks but cannot ship is not a quiet failure.
- What it reuses: `modules/hub/backup.py`, `modules/deadman/deadman-record` and `deadman-ping` (interface in modules/deadman/README.md), and the 35-min rule from Phase 2.

### 2. What the VPS runs to restore

On the VPS, from a clone of this repo at the manifest's commit (or main if that commit is missing):

- Hub: `modules/hub/hub.py` on a Unix socket, started from a copy of the newest verified backup in a fresh state directory (never the receive directory itself, so a restore cannot damage the evidence).
- Clock: the same `modules/clock/tick.py` and timer, started after the hub is up, so deadlines that passed during the outage fire once (idempotency keys, Phase 2 E1).
- Deadman: stays as it is on the VPS (it must keep alerting), plus a swap: while the VPS runs the hub, `deadman-check` watches the VPS's own tick and the main host's `vps-ok` reply path is off (no one to receive it).
- Not started on the VPS: runner, workers, merger, router. The hub on the VPS answers reads and takes writes, but nothing dispatches runs. This keeps the 60-min target small and avoids a second set of writers against GitHub. The user's cards stay visible through the hub and the GitHub board (which the old system keeps until Phase 6).
- Entry point: one script, `modules/restore/restore-hub` (step 3), with a `--drill` flag that uses a temp state dir, a high free port and no timers. Exit codes: 0 restored and checked, 2 no usable backup, 3 check failed. Output: one status line per phase with elapsed seconds, and a final line `restored event=N age=SEC`.
- The "restored" check: `GET /health`, the last event id equals the manifest, `integrity_check` = ok, and the contract read tests pass against the socket.

### 3. The drill: harness first, then once for real

On the harness (Phase 1 skeleton: fake clock, fake gh, fake claude in podman):

1. Two containers (or two temp dirs host-direct when podman is missing): `main` and `vps`, joined by a directory acting as the ssh transport (`DEADMAN_SEND_CMD` is already replaceable, Phase 2).
2. Scenario `vps-restore`: `main` runs the hub and the tick for 2 h of fake time with writes; the VPS receives backups. Stop `main` (kill -9 of the hub and the clock, fake clock keeps going). Advance 1 min at a time. Assert the alert on both file-backend channels at the 35 to 37 min mark (E4 reuse), then start `restore-hub` at the alert time and advance the fake clock by its recorded step costs; assert the restored hub is up within 60 min of the alert on the fake clock, event id at least the last acked one before the last good tick (loss under one tick).
3. Scenario `vps-both-down`: stop both; assert the third watcher (section 4 below) alerts, since neither host can.
4. Scenario `main-takeback` (see section 5).

Fake time proves the logic and the order. It cannot prove wall-clock restore time, so the real drill measures that:

1. Real drill, once, in a window the manager picks: stop the hub and clock on the main host (`systemctl stop`, a manager step: system units need a gsu run). Start a stopwatch. Record: time of last good ping, time of the alert on each channel, time `restore-hub` was started, time the restored hub answers.
2. Pass: alert within 35 min (the deadman's 1-min timer gives 36 to 37; the plan's wording is "within 35 min of the last tick", so the drill records the delay from the last tick and says which side of 35 it was), restored hub within 60 min of the alert, event id within one tick of the main host's last event.
3. Safety of the live system: the old system (board, router, workers) keeps running on GitHub through the drill, because the hub is shadow-only until Phase 5. Stopping the hub then stops nothing the user relies on before Phase 5. After Phase 5 starts, the real drill needs the manager to pick a quiet hour and expects a short pause in replies.
4. The drill script `tests/live/restore-drill.sh` prints a timeline and exits non-zero on a missed target. A `trap` always restarts the main host's units.

### 4. If both hosts are down at once: the third watcher (master section 9)

Today nobody alerts if both hosts are down. Options, all off both hosts:

| option | what it is | for | against |
|--------|-----------|-----|---------|
| A. Hosted check | healthchecks.io, the hosted service: the VPS (and the main host) ping a URL each tick; no ping in the grace period alerts by email, push or a webhook | made for the dead man's switch job; runs on someone else's machine; free tier is small (20 checks), we need 1 to 2; setup minutes | a third party gets a heartbeat URL (a secret) and an alert address; the vendor can change terms |
| B. Scheduled GitHub workflow | a cron workflow in this repo that reads the deadman's state (a heartbeat file the VPS commits, or a GitHub deployment status) and opens an issue when it is old | no new vendor; GitHub is already trusted | GitHub documents that scheduled runs can be delayed under load and are disabled after 60 days of no repo activity in public repos; if GitHub is the thing that is down, nobody alerts; a worker token cannot push workflow files (wiki/worker-notes.md) so a manager applies the YAML |
| D. Self-hosted check on a third machine | Healthchecks or Uptime Kuma push monitor on a host that is neither | no vendor | a third machine to run and patch; none today |
| C. Both | A as primary, B as a slow backup | different failure modes | two things to keep alive |

Recommendation (proposal; the manager decides): A, plus the heartbeat from the VPS only (the main host is already covered by the VPS deadman; the third watcher watches the VPS and, through one extra ping from the main host, both). B only as a fallback if rule 6 review rejects A. Reason: the one job B cannot do is alert when GitHub itself is the problem, and A can.

Third watcher (decided by this plan, #2749; the manager still confirms): do not use a scheduled GitHub workflow as the watcher. The tolerated lateness for the third watcher is about 70 min (2 x the 35 min target of master section 10: the VPS deadman must alert at 35 min, and the third watcher only covers both hosts down). Measured here (wiki/howto/github-scheduled-workflow-lateness.md, #2744): `schedule` runs a median 114 min late, p95 166 min and max 180 min, and about two thirds of the slots never ran (a 3 h cron gave 42 runs in 16 days, not about 128). That is over the 70 min budget at the median, so B cannot meet it, and the 5 min minimum in GitHub's docs says nothing about real delay. Keep A as the watcher. B may stay only as a daily backstop (alert after 24 h or more; keep the repo active so the 60-day disable never hits). Data gap: the howto measured only a 3 h cron and a daily cron, never a 5-min one. That does not change the choice, since the lateness seen is a lower bound; it matters only if B is kept as a faster backup, so then step 6 adds the throwaway 5-min workflow measurement. If A is chosen, that measurement is not needed.

Rule 6 review outline (global rule 6, done in the build step before anything is installed; the decision record goes in wiki/decisions via `tools/next-wiki-number wiki/decisions`):

- Source: vendor service run by the maintainer of the open source Healthchecks project; read how long it has existed, who owns it, release activity and the project's license (check on the project's GitHub page and the official docs).
- Code: no install on our hosts. A ping is one HTTPS GET or POST (`curl --max-time 10 --retry 3`); read the docs' ping API page. A self-hosted instance is the other branch (the project is open source) and is not recommended, since it would sit on one of the hosts it should watch.
- Permissions: what we send is a heartbeat only (a check UUID in the URL, no body or a short fixed status). What we hold: the ping URL (a secret: anyone with it can fake a heartbeat), an account (email), an alert address. Use a read-only API key only if we script the setup; none for pings.
- Dependencies: none on our side; list the integration used for alerts (email, or a webhook to ntfy) and its secret.
- Integrity and pinning: nothing downloaded; pin by recording the ping URL format and the date reviewed.
- Track record: search the vendor's status page and advisories; note outages.
- Privacy: pings expose the sender's IP to the vendor; check the vendor's data page for what pings store; ours carry no personal data and no hostnames in the check names (use `main-host`, `vps`).
- Failure of the third watcher itself: set a long grace (about 2 x the 35-min rule, so the accepted latency for "both hosts down" is about 70 min), alert on two channels, and test by stopping both pings.
- Record the review as a decision record before the manager adds the account (an account and a secret are a manager step).

Community opinion (labeled; not official docs). Reddit and Stack Exchange could not be read by this run. Reddit: reader returned nothing (#2885: asked about SQLite restore drill to a standby VPS, litestream vs online backup, alert when primary stops; the reader's summary had only off-topic threads and no on-topic comments or links). Retry (#3024): Reddit: asked via broker with a narrower query (SQLite restore drill to a standby host). Second retry (#3042): the retry also returned nothing; the query "SQLite restore drill to a standby VPS" (r/all, new, past year) came back with only a search header, no threads or comments ("[L4 router] Reddit summaries" comment 8070928423 on #2689, 2026-12-25). Third retry on a named subreddit (#3051): r/all cannot be searched by the reader, so it asked r/selfhosted ("sqlite backup restore test"); Reddit: answered with threads and comments, but none of the shown comments were on SQLite backup or restore tests (the hits were a notes app, a CI tool and a NAS case; the closest post, a restore from backup, had no comments shown), so r/selfhosted gave no Reddit opinion to cite. Source: the r/selfhosted "[L4 router] Reddit summaries" comment 8072088902 on PR #2699, the PR of card #3051 (2026-12-25). Community opinion from r/devops (#3051; labeled, not official docs; weak: 2 comments, no scores shown): the r/devops query for Phase 2 ("alert when a cron job stops running") also returned a deployment-practices thread (thread 3) with restore advice. Two comments say to run restore tests automatically; the thread's author runs them weekly and is considering daily. Same thread, single comments: restoring a dump loses writes made since, copy dumps off the box, health-check the new service before cutover, and one comment argues for a tested switchover. This supports this phase's scheduled restore drill. Source: the r/devops "[L4 router] Reddit summaries" comment 8072089133 on PR #2699 (2026-12-25). Web search found:

- Scheduled GitHub workflows are known to run late, to be dropped under load, and to be switched off after 60 days without repo activity; people work around it with keepalive actions or an outside scheduler. See the GitHub community discussion on missing assurance for scheduled jobs and the Hackernoon and dev.to write-ups in Sources.
- For a dead man's switch, practitioners say Healthchecks (waits for a ping) and Uptime Kuma (probes) solve different jobs; a late-ping check is the right shape, and one that runs inside the same homelab fails with it. The advice is a hosted check or a self-hosted instance on a separate machine. See the selfhosting.sh and betterstack comparisons in Sources.
- Existing projects (rule 7, second search): healthchecks (open source, the engine behind the hosted service), Upptime (GitHub-Actions-based monitor, shares the delay problem), and keepalive workflow actions. None goes into the build without its own rule 6 pass.

Open for the manager: A, C or D; whether to spend a gsu-free account step (the user or the manager signs up and stores the URL as a secret).

### 5. How the main host takes back over after the drill

Rule: exactly one hub writes at a time, and the old host is the default writer. Takeover runs in this order, by `modules/restore/takeback` (step 5, runs on the VPS then on the main host, guarded by a human "go"):

1. Freeze: stop the VPS hub's timers (clock), then stop the hub. A last backup is taken with the online API and verified. The VPS hub is now read-only evidence.
2. Ship back: send the last copy (and manifest) to the main host with the same checked path as section 1, reversed (a second forced-command receiver on the main host; a manager step).
3. Restore on the main host: stop the main hub if it is running, move its old database aside (never delete), put the VPS copy in place, start the hub, check as in section 2.
4. Compare: the event ids; any events the main host had after the VPS copy's last id (if main was alive and diverged) are listed in a report, not merged, and the manager decides. Phase 8 would add the fence that stops this class of split.
5. Resume: start the main clock, send `deadman-ping repair-ok`, and the VPS deadman clears its latch and sends the recovered note. The VPS clones stay for the next drill.
6. After a drill with no real data written on the VPS, takeback can skip steps 2-4 and only start the main host again; the script detects "no events past the shipped id" and says which path it took.

Failure handling: each step is idempotent and writes `takeback.state`; a re-run continues from the last done step. The old database is renamed, never overwritten (look at the target before overwriting, the project rule).

### 6. Decisions the review forced (human start, local mode, versions, secrets)

- The 35-min wording: the check runs each minute, so the alert comes 36 to 37 min after the last good ping. Decision here: the pass rule is "alert at most 37 min after the last ping" and Phase 2's deadman limit stays 35 min of silence. If the manager wants strictly 35, the limit moves to 33 (one number in `deadman-check`). X1 and the drill assert the same rule.
- Who starts the restore: a person, from a phone. The alert text carries the exact restore command and the VPS login hint (no secrets). Alert-to-start delay counts inside the 60 min. The VPS has a ready clone and environment, kept honest by `restore-hub --preflight` (runs daily on the VPS and raises an alert if the clone, key, disk or newest backup is bad).
- `backup-ok` is a separate file written by `receive-backup` into the deadman state directory; `ping.json` and Phase 2's tests are untouched. "Backup stale" has its own latch and once-per-outage note, separate from "ping stale"; test: stale, fresh, stale again gives two alerts and one recovered note between.
- Deadman while the VPS runs the hub: the VPS tick calls `deadman-ping` in local mode (`DEADMAN_SEND_CMD=deadman-record`), so the VPS's own check sees its own pings; the "main host down" latch is cleared by `takeback` (`repair-ok`) or the manual `reset` file, and a test shows it does not re-fire in a loop after a restore.
- Code version on restore: use the manifest commit only if its schema version equals the backup's; otherwise use main plus migrations (`modules/hub/migrations`). A backup whose schema is newer than the code is refused. Both cases are tested in step 3.
- What else the restored hub needs besides the database: its API tokens, socket auth secret and config. They are not in the backup (secrets stay out of copies). Each comes from the VPS's own secret store, set once by the manager; `--preflight` checks they exist. Backups hold journal text, so they get the same trust as the VPS disk: dedicated user, mode 0600, no encryption at rest (the manager confirms, see risks).
- Tick safety: `ship-backup` runs detached with `timeout 120`, never fails the tick, and uses the SQLite online backup API so the writer is not blocked for long. `restore-hub` refuses to run when the main host's state directory or hub socket exists (test: a mistyped run on the main host starts nothing).
- Takeback needs a receiver on the main host (a new forced-command key there): a security-boundary change, listed under "Needs the manager". `takeback` asks for a human "go" and refuses without it; tests pass `--yes`, and one test shows the default refuses. X5 also has a diverged case (main wrote events after the shipped id): the script lists them and stops.
- The ssh forced-command path is tested end to end once with a local sshd on a high port and a test key (step 1b); if sshd is missing in CI the test skips with a clear line and the live drill covers it.

### Interfaces and data summary

- `ship-backup` (main): in: hub socket, `VPS_HOST`; out: backup + manifest on the VPS, a `backup-ok` time. Exit 1 on failure, with one stderr line.
- `receive-backup` (VPS, forced command): in: a tar stream on stdin; out: verified copy or `receive-failed`; never runs the client's own command.
- `restore-hub` (VPS): described in section 2.
- `takeback`: described in section 5.
- Data on the VPS: `backups/hub-TICK.db`, `.json`, `backup-ok`, `receive.log`; the restored state dir is separate.

### What it reuses

From today's system: `modules/monitoring/heartbeat/` (GitHub-based break-glass alert, stays as is until Phase 6) and the claim of "each host watches the other". From Phase 1: `modules/hub/backup.py`, `tests/hub/test_backup_restore.sh`, the harness. From Phase 2: `modules/deadman/` (ping, record, check, channels), the 35-min rule, and `modules/watchdog/` (a failed `ship-backup` is a watchdog check `backup-fresh`). From Phase 3 and 4: nothing is required; the VPS runs no runner. Phase 4's step 13 exit report is useful but not a gate.

## How each exit test runs

All harness scenarios use `tests/harness/run-scenario NAME` and the fake clock; none uses `sleep`.

- X1, "main stopped, the VPS alerts within 35 min": scenario `vps-restore` part 1. Pings for 30 min, stop, advance 1 min at a time; first alert at the first check after minute 35 (assert the minute); one alert file per channel; a second hour adds none; a good ping adds one recovered note. Also a variant: pings fine but the backup stops: the alert says "backup stale" at the same minute. Mutation: set the limit to 45 min; the test fails.
- X2, "restore within 60 min of the alert": scenario `vps-restore` part 2. The fake-clock sum proves order and budget only; real time comes from a wall-clock test of `restore-hub` on a fixture of realistic size (each phase under 120 s) and from X6. `restore-hub` runs for real against the shipped copy (it is local file work, so it takes seconds on the fake clock; the scenario adds the recorded cost of each manual step as a configured number, and the test fails if the sum passes 3600 s). Asserts event id loss under one tick and `integrity_check` ok. Mutations: ship the wrong file (the receiver's SHA check must reject it); truncate the copy (rejected, old copy kept, restore uses the older one and the loss assertion then fails by design: the test expects the "stale" path to be reported).
- X3, receiver safety: `tests/restore/test_receive_backup.py`: a bad hash, a corrupt DB, a symlink target, a 1 GB claimed size, and `SSH_ORIGINAL_COMMAND` set to a shell command; all are refused and the old copy stays.
- X4, third watcher: scenario `vps-both-down` (plus cases: only the VPS stops while main pings; only main stops) with a fake hosted check (a local HTTP server that records pings and fires a fake alert when the grace passes). Asserts one alert after the grace, and none while pings arrive.
- X5, takeback: scenario `main-takeback`: after the drill, run `takeback`; asserts one writer (the VPS hub stopped before the main hub starts), the old DB kept, event ids match, kill the script mid-way and re-run: same end state. Mutation: skip the freeze; a test fails (two writers).
- X6, the real drill (`tests/live/restore-drill.sh`): live, manager-run. It is the only test that touches real hosts and the only one that measures wall-clock time. The exit report marks it "waiting for the manager" until it has run, as Phase 2 does for its live tests.

Section 16 checks this plan depends on: "How late GitHub scheduled workflows run, if one becomes the third watcher" is closed here by a measurement step (step 6: a throwaway workflow with a 5-min schedule logged for a day, only if option B or C is chosen; otherwise the check is answered by "not used, hosted check chosen"). If the hosted check is chosen, the check closes as "not used". The Phase 2 checks (`OnFailure=` for oneshot timers, `claude -p` from a root unit) are not used here.

## Phases

Each step is one PR aiming under about 400 changed lines (the grader's limit, wiki/worker-notes.md); a step over it moves its tests to a second PR. One worker run is 60 min, so each step is sized for that or says how it splits.

1a. Receiver. Title "#NNN Restore: receive-backup with checks". Needs merged: Phase 1 steps 3 and 6 (store, backup), Phase 2 step 3 (deadman-record pattern). Files: `modules/restore/receive-backup`, `modules/restore/README.md`, `tests/restore/test_receive_backup.py`. Done when: X3 passes (all refusals, old copy stays), retention keeps 8 plus 7 daily (driven by the fake clock, restart-safe) and prunes only after a verified rename, `backup-ok` is written, and two mutations (skip the SHA check; prune before rename) each fail a test.
1b. Shipper. Title "#NNN Restore: ship-backup and ssh round trip". Needs merged: 1a. Files: `modules/restore/ship-backup`, `tests/restore/test_ship_backup.py`, `tests/restore/test_ssh_forced_command.sh`. Done when: a round trip over a directory transport and over a local sshd (high port, test key) gives a verified copy, the timeout and detach rules hold, and a failed ship never fails a fake tick.
2. Freshness into the deadman. Title "#NNN Deadman: backup-ok freshness alert". Needs merged: 1a, Phase 2 steps 3 and 4 (the `checks.d` interface). Files: `modules/deadman/deadman-check` (edit), `modules/deadman/README.md`, `modules/watchdog/checks.d/backup-fresh`, `tests/deadman/test_backup_stale.py`. Done when: a stale backup alerts at the 35-min mark with text "backup stale" and the exact restore command, with its own latch (stale, fresh, stale gives two alerts and one recovered note), a fresh backup with a missing ping still alerts as before, and the Phase 2 deadman tests pass unchanged. Edits an existing Phase 2 file: the PR runs its full test file.
3. Restore script. Title "#NNN Restore: restore-hub script and checks". Needs merged: 1a, Phase 1 steps 3-6 (real hub, schema, backup), Phase 2 steps 1-2 (clock). Files: `modules/restore/restore-hub`, `tests/restore/test_restore_hub.py`. Done when: `--preflight` and the main-host refusal work, the schema-match and schema-newer cases pass, `restore-hub --drill` restores from a fixture backup on a free port, prints the phase timeline, exits 0/2/3 as listed, and the restored hub passes the contract read tests; a mutation (restore into the receive dir; skip the event-id compare) fails a test.
4. Harness scenarios for the exit. Title "#NNN Harness: vps-restore and vps-both-down scenarios". Needs merged: 1a, 1b, 2, 3, Phase 1 step 2 (harness skeleton). Files: `tests/harness/scenarios/vps-restore/`, `tests/harness/scenarios/vps-both-down/`, a fake hosted check in `tests/harness/` (a small HTTP server), `tests/harness/fake-hosted-check`. Done when: X1, X2 and X4 pass in podman (or host-direct), each with its mutation failing. Default split: 4a is `vps-restore`, 4b is `vps-both-down` with the fake check (one worker run each). The second-channel choice only changes the channel name in the scenario's setup.
5. Takeback. Title "#NNN Restore: takeback script and scenario". Needs merged: steps 3 and 4a (not in parallel with 4a). Files: `modules/restore/takeback`, `modules/restore/receive-backup-main` (the main host's receiver, a separate file), `tests/harness/scenarios/main-takeback/`, `tests/restore/test_takeback.py`. Done when: X5 passes (including the diverged case and the refusal without a go), kill-and-rerun gives the same end state, the old DB is kept, and the skip-freeze mutation fails.
6. Third watcher record and heartbeat. Title "#NNN Third watcher: rule 6 review and heartbeat ping". Needs merged: Phase 2 steps 1 and 3 (tick, deadman). Files: `wiki/decisions/NNNN-third-watcher.md` (number from `tools/next-wiki-number wiki/decisions`), `wiki/inventory/dependencies.md`, `modules/deadman/third-watcher-ping`, `tests/deadman/test_third_watcher_ping.py`. Done when: the decision record holds the review from section 4 with real facts for the option chosen (links, dates), the ping script sends to a fake URL with a timeout and never fails the tick, and it is off unless a URL file exists. If option B or C is chosen, a throwaway workflow measurement is added to the PR body as YAML under "Needs the manager" (workers cannot push workflow files).
7. Install how-to and the real drill. Title "#NNN Phase 7: install steps and restore-drill script". Needs merged: steps 1a-6. Files: `wiki/howto/install-vps-restore.md`, `tests/live/restore-drill.sh`, `tests/live/restore-drill-dry-run.sh`. Done when: the how-to lists every manager step under a "Needs the manager" heading with exact commands (VPS key and forced-command lines, VPS clone, units, the third watcher account and secret), the drill script passes `shellcheck` and a dry run against the fakes, and an exit report on #1728 lists X1-X6 with a pasted run each (X6 marked "waiting for the manager" until run). The phase is not done until the manager runs X6; the report names that as the open item.

Order: 1a first; then 1b, 2, 3 and 6 can run side by side (they share only the deadman files: 2 edits `deadman-check`, 6 adds a new file). 4a and 4b follow 1-3. Step 7 has slack for what the real drill finds. 5 follows 3 and 4. 7 last. Two days is tight: 7 steps at about 60 min each is within it if three run in parallel; if the phase slips, step 5 moves to the join day and the exit still holds, since the takeback is not in the exit text (but the drill is not complete without it, so the report says so).

## Risks and open questions

- Phase dependencies: this plan needs the real hub with `modules/hub/backup.py` (Phase 1 step 6), the deadman (Phase 2 step 3), the harness (Phase 1 step 2) and the clock (Phase 2 steps 1 and 2) on main. The repo already has these directories; step 1 first reads their actual interfaces and lists any difference in the PR. Phase 5 (roles) is not a dependency.
- The 35-min wording: the deadman checks each minute, so the alert lands 36 to 37 min after the last good ping. The master's "within 35 min" is read as "after 35 min of silence". The manager confirms, or the deadman's rule moves to 33 min (a one-line change in Phase 2's check).
- Wall-clock restore time is unproven until X6. Mitigation: `restore-hub` prints a timeline; the drill's numbers go on #1728.
- Live-system risk: low until the real drill. Code is added only; installing is a manager step. The real drill stops the main hub. Before Phase 5 that is harmless; after, schedule it in a quiet hour.
- Two writers: the VPS never runs the runner or dispatches work, takeback freezes the VPS hub first, and the old database is never overwritten. Real protection (an epoch fence) is Phase 8.
- The VPS is also a single host with its disk and RAM: unknown size. Step 1 measures the backup size and the VPS disk, and the receiver refuses at 80% disk. The VPS RAM is not measured here: step 3 records the restored hub's RSS.
- Secrets: the VPS key, the GitHub token for the issue alert (Phase 2 approval) and the third watcher's ping URL are manager steps (master section 15). None goes into a PR.
- Backup contents: the hub holds journal text and may hold comment text from GitHub; the copy on the VPS has the same sensitivity as the original. Files are mode 0600 and the VPS user is dedicated. The restored hub treats stored text as data, as before.
- Third-party risk of option A: a heartbeat URL leaks the check; rotate by making a new check.
- The real drill may stop the hub while Phase 5 is serving real work: run it before Phase 5's first cut-over or in a quiet window the manager names.
- Open (manager): no encryption at rest on the VPS (confirm); second channel, VPS key location (table above); option A, B or C for the third watcher; whether the real drill may run before Phase 5 ends.
- Open: whether the hub's schema version on the VPS clone can differ from the backup's. Step 3 refuses a copy whose schema is newer than the code, and the manifest's commit is used to check out matching code.

## Sources

Official docs:

- SQLite online backup API: https://www.sqlite.org/backup.html
- SQLite WAL: https://www.sqlite.org/wal.html
- OpenSSH sshd authorized_keys (forced command, restrict): https://man.openbsd.org/sshd.8
- systemd.timer: https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html
- systemd.service: https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html
- GitHub Actions, events that trigger workflows (schedule): https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows
- GitHub, disable and enable workflows: https://docs.github.com/en/actions/how-tos/manage-workflow-runs/disable-and-enable-workflows
- Healthchecks docs: https://healthchecks.io/docs/
- Google SRE, monitoring: https://sre.google/sre-book/monitoring-distributed-systems/

Practitioner writing (opinion, from web search 2026-12-21):

- No assurance on scheduled jobs: GitHub community discussion 27130
- Hackernoon, a GitHub Actions cron job can disappear: https://hackernoon.com/your-github-actions-cron-job-can-disappear-without-failing
- Keepalive for scheduled workflows: https://dev.to/gautamkrishnar/how-to-prevent-github-from-suspending-your-cronjob-based-triggers-knf
- Uptime Kuma vs Healthchecks: https://selfhosting.sh/compare/uptime-kuma-vs-healthchecks/
- Uptime Kuma alternatives: https://betterstack.com/community/comparisons/uptime-kuma-alternative/

Community (Reddit): not read by this run; asked through the PR body.
