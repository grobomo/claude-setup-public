# Install the clock, watchdog, repair run and deadman (Phase 2)
<!-- Index: Install clock and repair run (Phase 2) || manager steps with check and undo, seeded-fault and real-alert tests (#1910, part of #1728) -->
Topics: deploy-and-services testing

Source: wiki/plans/rebuild-phase-2.md (step 7, exit E4, E8, E9), modules/clock/README.md, modules/watchdog/README.md, modules/deadman/README.md, wiki/decisions/0161-phase7-second-channel-and-vps-key.md, wiki/decisions/0168-second-channel-email-via-healthchecks.md (second channel: replaces 0161's ntfy), tests/live/seed-fault-repair.sh, tests/live/deadman-real-alert.sh. Nothing here is installed yet: every step below needs the manager (sudo, an ssh key, a token or a secret). A worker only wrote the page and the two tests.

Placeholders: `ACCT` is the Claude account, `VPS` the VPS host, `USER` the VPS user, `R` the clone path (`/opt/claude-setup`). Use real values only on the hosts, never in the wiki or a PR.

## What is installed, and what each test proves

- Clock tick, every 15 min, main host: `clock.service`, `clock.timer` and `clock-failed.service` in `modules/clock/`.
- Watchdog, every 5 min, main host: `watchdog.service`, `watchdog.timer` and `checks.d/` in `modules/watchdog/`.
- Repair run (one `claude -p`, started by the watchdog), main host: `modules/watchdog/repair-run.service`.
- Deadman ping, main host: `modules/deadman/deadman-ping` (called by the tick, the repair run and `start-repair`).
- Deadman check, every minute, VPS: `modules/deadman/deadman-check`.

- `tests/live/check-repair-login.sh` (#1793): login, memory limit and file owners of the repair unit.
- `tests/live/seed-fault-repair.sh` (E9): a seeded fault starts exactly one real repair run, which leaves a handoff.
- `tests/live/deadman-real-alert.sh` (E4 live): stopped pings give a real alert on every channel; with one channel blocked the others still alert and the blocked one catches up after the unblock.

Order: 1 files, 2 account state, 3 VPS key, 4 secrets, 5 units, 6 login check, 7 seeded fault, 8 real alert.

## Needs the manager

Every step has a Check and an Undo. Sudo steps need a sudo plan first (the exact commands, written before the grant). Run the dry runs first, they touch nothing:

```
T=tests/live
bash $T/seed-fault-repair-dry-run.sh
bash $T/deadman-real-alert-dry-run.sh
```

### 1. Files (gsu)

Root-owned, not writable by group or others (the repair run must not be able to edit its own allow-list):

```
git clone REPO_URL R
chown -R root:root R
chmod -R go-w R
```

Check (shows `root` and no write bit for group or other):

```
W=R/modules/watchdog
A=$W/repair-allowlist.txt
stat -c '%U %a' $W/repair-run
stat -c '%U %a' $A
```

Undo: `rm -rf R`.

### 2. State directories and spool (gsu)

`clock.service` writes `/var/lib/clock`; `watchdog.service` makes `/var/lib/watchdog` itself (`StateDirectory=`, mode 0755). The repair run writes handoffs into the account's spool:

```
install -d -o root -m 0755 \
  /var/lib/clock
install -d -o ACCT -m 0700 \
  /home/ACCT/spool
```

The units say `User=claude` and `ReadWritePaths=/home/claude/spool`: edit both to the real account before the install (step 5), in the installed copy only.

Check:

```
ls -ld /var/lib/clock
ls -ld /home/ACCT/spool
```

Undo: remove both directories (handoffs hold repair text: delete on purpose).

### 3. Deadman key (VPS and main host)

One key for the ping, own forced command (decision 0161, key per job). On the main host, no passphrase:

```
K=~/.ssh/deadman-ping
ssh-keygen -t ed25519 -N "" -f $K
cat $K.pub
```

On the VPS, one line in `~/.ssh/authorized_keys` of USER, all on one line:

```
command="R/modules/deadman/
deadman-record",restrict
ssh-ed25519 AAAA... deadman-ping
```

On the main host the units need this value for `DEADMAN_SEND_CMD` (the second line, with `$O` written out, on one line):

```
O="-o BatchMode=yes"
ssh -T -i KEY $O USER@VPS
```

It goes in an `Environment=` line in the clock, watchdog and repair-run units; see Gaps).

Check: the first line opens no shell; after the ping, `ping.json` on the VPS shows the time.

```
S="ssh -i KEY -T USER@VPS"
$S </dev/null
echo "ping ok $(date +%s)" | $S
```

On the VPS:

```
cat ~/deadman/ping.json
```

Undo: delete the line from authorized_keys (the key stops at once) and `rm KEY KEY.pub`.

### 4. VPS token and second-channel secret (the user or the manager)

Both are secrets: never print or paste them, and never write them into the repo.

- GitHub token for the GitHub channel (an issue in the project repo): a fine-grained token, issues write only, in a file on the VPS, mode 0600.
- Healthchecks ping URL (decision 0168): the project ping URL of the account from 0159, in a file on the VPS, mode 0600. The account is the user's (sign-up with their email on the phone browser); its email integration is the push. No phone app.
- Healthchecks read-only API key, for the live test only (step 8 reads the alert check's state), in a second 0600 file.

- Web Push to the home-screen app (decision 0171), a gsu step the user approves: copy the app's VAPID private key (`vapid-private.pem` in the comms app state dir) to a 0600 file on the VPS, and a copy of `push-subs.json` next to it (0600). Never print the key. After that the main host keeps the copy current by itself: install the `send-push-subs` units and their own key (below).

Automatic copy of `push-subs.json` (#2078, decision 0171): a second key with its own forced command, never the ping key (a stolen ping key must not be able to replace the list). On the main host:

```
K=~/.ssh/deadman-subs
ssh-keygen -t ed25519 -N "" -f $K
```

On the VPS, one line in `authorized_keys`, all on one line (`DEADMAN_SUBS_FILE` defaults to `~/deadman/push-subs.json`; use that path as SUBS_FILE below):

```
command="R/modules/deadman/
deadman-subs-record",restrict
ssh-ed25519 AAAA... deadman-subs
```

On the main host copy `modules/deadman/send-push-subs.{path,service,timer}` to `~/.config/systemd/user/`, replace R, STATE_DIR, KEY (`~/.ssh/deadman-subs`), USER and VPS, then enable the `.path` and `.timer` units. The path unit runs the sender when the app writes the file; the hourly timer retries a failed copy. Check: `journalctl --user -u send-push-subs` shows `send-push-subs: sent` once, then `unchanged`. Undo: disable both units and remove the key line.

Then set `DEADMAN_CHANNELS` in the check's unit to four entries joined by commas: `file:DIR`, `webpush:SUBS_FILE:KEY_FILE`, `github:TOKEN_FILE:OWNER/REPO` and `hc:URL_FILE` (the two files from this step; full example in modules/deadman/README.md).

```
umask 077
read -rs X
printf %s "$X" \
  > ~/.config/deadman/hc-ping-url
unset X
```

Check: `ls -l` shows `-rw-------`. Undo: delete the file; revoke the token on GitHub; if the ping URL leaked, make a new ping key in Healthchecks (anyone with it can raise or clear alerts).

### 5. Units (gsu)

Draft files, root-owned copies with the account edited in. Sudo plan (placeholder):

```
SUDO PLAN #NNNN (exact commands):
C=R/modules/clock
W=R/modules/watchdog
D=/etc/systemd/system
install -m 0644 $C/clock.service \
  $C/clock.timer \
  $C/clock-failed.service $D/
install -m 0644 $W/watchdog.service \
  $W/watchdog.timer \
  $W/repair-run.service $D/
systemctl daemon-reload
systemctl enable --now \
  clock.timer watchdog.timer
```

The seeded-fault check is already in `checks.d/` of the clone. It is a no-op until the marker file exists, and only root can create it.

On the VPS the `deadman-check` timer is a user unit (needs `loginctl enable-linger USER` once, which needs root); no draft file for it exists yet (see Gaps).

Check: verify passes and both timers are listed. After 15 min `last-tick` is recent and the VPS has a fresh `~/deadman/ping.json`.

```
U=/etc/systemd/system
V="systemd-analyze verify"
$V $U/clock.service
$V $U/watchdog.service
$V $U/repair-run.service
systemctl list-timers
cat /var/lib/clock/last-tick
```

Undo (all sudo): stop the timers, remove the files, reload.

```
systemctl disable --now clock.timer
systemctl disable --now watchdog.timer
systemctl daemon-reload
```

Remove only after stopping the timers, or the watchdog's missing tick check starts repair runs.

### 6. Login check (gsu, once)

```
bash R/tests/live/\
  check-repair-login.sh
```

Check: ends `ok: repair login check`. If the login is not found, the plan's fallback applies (`Environment=HOME=` plus the credentials path; else a user unit through linger). Fix this before step 7.

### 7. Seeded fault, E9 (gsu for the marker and the journal)

Run in a quiet hour. It takes 10 to 40 min (two watchdog runs, then a real `claude -p`). One repair run counts against the daily cap of 4. Set (placeholders, each line a complete command):

```
M=/var/lib/watchdog/seed-fault
U=repair-run.service
export SEED_CREATE_CMD="sudo touch $M"
export SEED_REMOVE_CMD="sudo rm -f $M"
export SEED_STARTS_CMD='journalctl \
  -u repair-run.service --no-pager \
  --since "@$SEED_SINCE" \
  | grep -c "Started "'
export SEED_MEMMAX_CMD="systemctl \
  show -p MemoryMax --value $U"
export SEED_MEM_EXPECT=2147483648
export SEED_HANDOFF_DIR=\
  /home/ACCT/spool
W=R/modules/watchdog
export SEED_ALLOWLIST=\
  $W/repair-allowlist.txt
bash R/tests/live/\
  seed-fault-repair.sh
```

`SEED_STARTS_CMD` may need the journal group or sudo; if `grep -c` prints 0 although a run started, check the unit's journal line text and adjust the grep. The seeded check fails while the marker exists; the marker is always removed by a `trap` (also on Ctrl-C). The script removes it itself once the handoff is there, so no second run follows.

Targets: exactly one start, `MemoryMax` as configured, a handoff that names the `seed-fault` check and carries the installed allow-list's hash. The output ends `SEED TEST PASSED` or `SEED TEST FAILED: N`. The handoff lists the run's `permission_denials`. That every tool call stayed inside the allow-list is not checked by the script: open the newest `handoff-*.json` and read its `result` once by hand.

Undo: if the trap says `REMOVE FAILED`, run the remove command by hand. The repair run itself changes nothing outside the account's own files.

### 8. Real alert, E4 live (gsu to stop the clock; needs the channel backends)

The test stops the pings for about 37 min, twice (about 100 min in all). Both rounds clear their own state with `DM_RESET_CMD`. Set:

```
S="sudo systemctl"
export DM_STOP_CMD=\
  "$S stop clock.timer"
export DM_START_CMD=\
  "$S start clock.timer"
export DM_LAST_PING_CMD="PING_CMD"
export DM_CHANNELS="hc=HC_CMD
github=GITHUB_CMD"
export DM_BLOCK_CMD="BLOCK_CMD"
export DM_UNBLOCK_CMD="UNBLOCK_CMD"
export DM_RESET_CMD="RESET_CMD"
bash R/tests/live/\
  deadman-real-alert.sh
```

- `PING_CMD` prints the epoch seconds of the last good ping: the `at` field of `~/deadman/ping.json` on the VPS, read over ssh.
- Each `HC_CMD` and `GITHUB_CMD` exits 0 once this outage's alert is visible on that channel, using `$DM_SINCE` (epoch seconds of the stop) to ignore old alerts: a Healthchecks API read of the alert check (status down, last ping after `$DM_SINCE`; read-only key from its 0600 file, never typed into a shared place; the `hc:` backend card names the exact call) and a `gh issue list` for the alert issue. The user also confirms the alert email reached the phone: that is the point of the channel.
- The first channel is the one blocked in round 2. `BLOCK_CMD` and `UNBLOCK_CMD` make it fail and work again (for hc: point the URL file at an invalid host name and back, or set `DEADMAN_CHANNELS` in the check's unit without it and back).
- `RESET_CMD` sends `ping repair-ok` and `ping ok` through the forced command, then waits for the "recovered" note (or removes `alert-state.json` on the VPS).

Targets: alert at most 37 min after the last ping on every channel, in both rounds; in round 2 the blocked channel shows nothing until the unblock and then catches up within 5 min. The output ends `DEADMAN ALERT TEST PASSED` or `DEADMAN ALERT TEST FAILED: N`. Check: post the output on #1728.

Undo: the trap starts the clock timer again (and undoes a block). If it says `START FAILED`, start `clock.timer` by hand. Close the test issues it opened.

## Gaps between the plan and the merged files

- `clock-failed.service` still only logs; its own header says a later step replaces `ExecStart` with `deadman-ping fail`. A stopped or failed tick therefore alerts through the missing ping only.
- No `Environment=DEADMAN_SEND_CMD` or `DEADMAN_HOST` in `clock.service`, `watchdog.service` or `repair-run.service`: the ping falls back to `ssh deadman` (a host alias). Set the variable in the installed copies (step 3).
- No unit for `deadman-check` (VPS, 1-min timer) and none for `deadman-check`. Write it from the draft before step 5 works end to end. The hub unit exists (`modules/hub/claude-hub.service`); `clock.service` calls its socket `/run/claude-hub/hub.sock` (#2073).
- Unit paths use `/opt/claude-setup` and `User=claude`; the real account and path differ.
- The exit report on #1728 (E1 to E10, one pasted run each, E9 and the live alert marked "waiting for the manager's install") is not part of this page.
