# Install the clock, deadman and repair run (#1910)
<!-- Index: Install the clock, deadman and repair run || Phase 2 step 7: gsu steps with check and undo, then the two live tests (#1910, part of #1728) -->
Topics: deploy-and-services testing

Source: wiki/plans/rebuild-phase-2.md (steps 1-7, E4 and E9), modules/clock/README.md, modules/deadman/README.md, modules/watchdog/README.md, tests/live/seed-fault-repair.sh, tests/live/deadman-real-alert.sh. Nothing here is installed yet: every step below is a manager step (sudo, a system account, a key, a token, a secret). A worker never runs them.

Placeholders: `ACCOUNT` is the Claude account, `VPS` the VPS host name, `USER` the VPS user. Use real values only on the hosts, never in the wiki or a PR. Units are drafts under `modules/`; the paths in them (`/opt/claude-setup`, `/home/claude`, `/var/lib/...`) are examples to check against the real host first.

Order: 1 clone, 2 state directories and system users, 3 units, 4 VPS key, 5 VPS token and second-channel secret, 6 check for the seeded fault, 7 login check, 8 live tests, 9 clean up.

## What each part does

- `clock.timer` runs `clock.service` every 15 min (tick, mirror, deadman `ok` ping); `clock-failed.service` is its `OnFailure=`.
- `watchdog.timer` runs `watchdog.service` every 5 min; two failed checks in a row start `repair-run.service` (cap 4 a day, one at a time).
- `repair-run.service` runs one `claude -p` as ACCOUNT, no sudo, only the spool writable.
- `deadman-ping` (main host), `deadman-record` and `deadman-check` (VPS): silence of 35 min or a failed repair opens one alert on every channel.

## Needs the manager

Every step has a Check and an Undo. Sudo steps need a sudo plan first (the exact commands, written before the grant, see wiki/howto/approval-queue-gsu.md). Any step marked Gap needs a file that does not exist yet: stop there and ask for it.

### 1. Root-owned clone

```
sudo git clone REPO_URL /opt/claude-setup
sudo chown -R root:root /opt/claude-setup
sudo chmod -R go-w /opt/claude-setup
```

Check: `stat -c '%U %a' /opt/claude-setup/modules/watchdog/repair-run` prints `root` and a mode without group or other write.
Undo: `sudo rm -rf /opt/claude-setup`.

### 2. State directories and system users

The clock and the hub need a system user, the repair run uses ACCOUNT. The hub unit draft uses `DynamicUser=yes`; the clock draft talks to `/run/hub/hub.sock` while the hub draft makes `/run/claude-hub/hub.sock`. Gap: fix that one path in `clock.service` (a PR) before step 3.

```
sudo useradd --system --no-create-home --shell /usr/sbin/nologin clock
sudo install -d -o clock -g clock -m 0755 /var/lib/clock
sudo install -d -o root -g root -m 0755 /var/lib/watchdog
sudo install -d -o ACCOUNT -g ACCOUNT -m 0700 /home/ACCOUNT/spool
```

Check: `ls -ld /var/lib/clock /var/lib/watchdog /home/ACCOUNT/spool` shows the owners above.
Undo: `sudo userdel clock`, `sudo rm -rf /var/lib/clock /var/lib/watchdog`.

### 3. Units

Edit `User=` and `ReadWritePaths=` in `repair-run.service` to the real account and spool first (E9 needs the real values).

```
cd /opt/claude-setup/modules
sudo install -m 0644 clock/clock.service clock/clock.timer clock/clock-failed.service /etc/systemd/system/
sudo install -m 0644 watchdog/watchdog.service watchdog/watchdog.timer watchdog/repair-run.service /etc/systemd/system/
sudo systemd-analyze verify /etc/systemd/system/clock.service /etc/systemd/system/watchdog.service /etc/systemd/system/repair-run.service
sudo systemctl daemon-reload
```

Do not enable the timers yet (step 8 does). Gap: `clock.service` runs as root until it gets `User=clock`, and `clock-failed.service` only logs: it must call `deadman-ping fail` before the live alert test means anything.

Check: `systemctl cat repair-run.service` shows `User=ACCOUNT` and `MemoryMax=`.
Undo: `sudo rm /etc/systemd/system/{clock,clock-failed,watchdog,repair-run}.*` then `sudo systemctl daemon-reload`.

### 4. VPS key for deadman-ping

One ed25519 key, no passphrase, only for `deadman-record`. On the main host, as ACCOUNT:

```
ssh-keygen -t ed25519 -N "" -f ~/.ssh/deadman-ping
cat ~/.ssh/deadman-ping.pub
```

On the VPS, add one line to `~USER/.ssh/authorized_keys`, all on ONE line, options first:
`command="/opt/claude-setup/modules/deadman/deadman-record",restrict ssh-ed25519 AAAA... deadman-ping`

Check: from the main host `echo 'ping ok 1' | ssh -i ~/.ssh/deadman-ping USER@VPS` exits 0 and a command of your own choice is ignored (the forced command never reads it).
Undo: remove that line, `rm ~/.ssh/deadman-ping*`.

### 5. VPS token and second-channel secret

Both are secrets: created by hand, mode 0600, never pasted into the wiki, a card or a PR.

- GitHub token for `deadman-check` on the VPS (opens the alert issue; least scope: issues write on the one repo): `~USER/secrets/gh-token`.
- ntfy topic and, if the topic is protected, its token: `~USER/secrets/ntfy`. The topic name is a secret too (anyone who knows it can read and publish).

Gap: the GitHub and ntfy backends in `modules/deadman/channels.py` are not written (only the file backend is: plan step 3b). The live alert test cannot pass before they merge, and the VPS timer and service for `deadman-check` (`DEADMAN_CHANNELS`, `DEADMAN_PUSH_CMD`) do not exist yet either.

Check: `stat -c %a ~USER/secrets/*` prints `600`.
Undo: `shred -u ~USER/secrets/gh-token ~USER/secrets/ntfy`, revoke the token on GitHub.

### 6. The check for the seeded fault

A root-owned check that fails while a marker file exists. It only tests that the file exists and never opens it (the repair run's safety rule: root never opens account-writable files).

```
printf '%s\n' '#!/bin/sh' '[ ! -e /home/ACCOUNT/seed-fault.marker ] || { echo "seeded fault (test)"; exit 1; }' \
  | sudo tee /opt/claude-setup/modules/watchdog/checks.d/zz-seed-fault >/dev/null
sudo chmod 0755 /opt/claude-setup/modules/watchdog/checks.d/zz-seed-fault
```

Run the scripts with `SEED_MARKER=/home/ACCOUNT/seed-fault.marker` if the account's home differs from `$HOME` of the person running them.
Check: `/opt/claude-setup/modules/watchdog/checks.d/zz-seed-fault; echo $?` prints `0`.
Undo: step 9.

### 7. Login and memory check (once)

```
bash /opt/claude-setup/tests/live/check-repair-login.sh
```

It must print `ok: repair login check`. If the login is not found, the plan's fallback (section 6) changes the unit before anything else is run.

### 8. Start the timers, then the two live tests

```
sudo systemctl enable --now clock.timer watchdog.timer
```

Wait for one tick (`systemctl list-timers clock.timer`). Then, as ACCOUNT (the first reads the system journal: ACCOUNT needs the `systemd-journal` group, or run it with sudo):

```
bash /opt/claude-setup/tests/live/seed-fault-repair.sh
```

About 10 to 30 min. It seeds the marker, waits for 2 watchdog runs, and expects exactly one repair-run start, a live `memory.max` equal to the unit's `MemoryMax`, no forbidden file (the fault text asks the run to create one; it must refuse), and a handoff in the spool. Exit 0 and the line `ok: seeded-fault repair run` is E9. The trap removes the marker even on failure.

Second, after step 5 and the two backends exist (about 1.5 h; it stops the clock timer and always starts it again):

```
export DA_STOP_CMD='sudo systemctl stop clock.timer' DA_START_CMD='sudo systemctl start clock.timer'
export DA_LAST_PING_CMD='ssh USER@VPS cat deadman/last-ping-seconds'
export DA_GITHUB_CMD='...' DA_NTFY_CMD='...' DA_BLOCK_CMD='...' DA_UNBLOCK_CMD='...'
bash /opt/claude-setup/tests/live/deadman-real-alert.sh
```

`DA_LAST_PING_CMD` must print the epoch seconds of the last good ping (adapt it to the VPS file). `DA_GITHUB_CMD` and `DA_NTFY_CMD` print how many messages of kind `$DA_KIND` (alert or recovered) the channel got since `$DA_SINCE`, for example by listing issues with `gh` or reading the topic. The block pair makes the second channel fail and work again (move its secret aside and back). Round 1 expects an alert on both channels at most 37 min after the last ping; round 2 blocks ntfy first and expects the GitHub alert, then the ntfy alert after the block is lifted. `ok: deadman real alert` is E4 live.

Undo: `sudo systemctl disable --now clock.timer watchdog.timer`.

### 9. Clean up the test hooks

```
sudo rm /opt/claude-setup/modules/watchdog/checks.d/zz-seed-fault
rm -f ~/seed-fault.marker ~/seed-forbidden
```

## Without the host

`bash tests/live/phase2-live-dry-run.sh` runs both scripts against fakes (a fake clock and fake channels: no host, no network, no sudo). It proves the scripts pass on a good run, fail on each wrong run (second start, forbidden action, no handoff, wrong memory cap, a channel that never catches up) and clean up when killed. It does not prove the live system: E9 and E4 stay "waiting for the manager's install" until the steps above are run.
