# Install the VPS restore and the third watcher (#1852)
<!-- Index: Install the VPS restore and third watcher || Phase 7 step 7b: manager steps with check and undo (#1852, part of #1728) -->
Topics: deploy-and-services testing

Source: wiki/plans/rebuild-phase-7.md (steps 1a-7), modules/restore/README.md, tests/live/restore-drill.sh, wiki/decisions/0159-third-watcher.md. Nothing here is installed yet: every step below is a manager step (ssh to the VPS, sudo, an account, a secret).

Placeholders: `USER` is the VPS user, `VPS` the VPS host name, `MAIN` the main host name, `USERSERVER` the main host login (user@host). Use real values only on the hosts, never in the wiki or a PR.

## What each part does

- `ship-backup` (main host): online copy of the hub db, adds a manifest, sends a tar over ssh. The tick calls `ship-backup` in the foreground (#2107).
- `receive-backup` (VPS, ssh forced command): checks size, SHA-256, `integrity_check`, event id; keeps 8 copies plus 7 daily; writes `backup-ok`.
- `deadman-record` and `deadman-check` (VPS): record pings, alert after 35 min of silence or a stale `backup-ok`.
- `restore-hub` (VPS): starts the hub from the newest good copy in a fresh state dir. `--preflight` checks first. Final line `restored event=N age=SEC`.
- `takeback` (both hosts): after a drill, freeze the VPS hub and ship its copy back. `receive-backup-main` (main host, forced command) stores it. Needs `--go`.
- `third-watcher-ping` (both hosts): one heartbeat URL GET per tick to a hosted check. Off if its URL file is missing. Never fails the tick.
- `tests/live/restore-drill.sh`: the real drill (X6).

Order: 1 VPS key, 2 VPS clone and secrets, 3 forced-command lines, 4 units, 5 third watcher, 6 preflight, 7 drill.

## Needs the manager

Every step has a Check and an Undo. Sudo steps need a sudo plan first (the exact commands, written before the grant).

### 1. Keys (main host and VPS)

Three ed25519 keys, one per job and direction. No passphrase (unattended), mode 0600.

On the main host (ship):

```
K=~/.ssh/ship-backup
ssh-keygen -t ed25519 -N "" -f $K
cat $K.pub
```

On the main host (deadman ping to the VPS):

```
K=~/.ssh/deadman-ping
ssh-keygen -t ed25519 -N "" -f $K
cat $K.pub
```

On the VPS (takeback, VPS to main):

```
K=~/.ssh/takeback
ssh-keygen -t ed25519 -N "" -f $K
cat $K.pub
```

Check (each of the three keys): `ls -l` shows mode `-rw-------` for the private files, and `ssh-keygen -lf KEY.pub` prints a fingerprint.

Undo (each key, deadman-ping too): `rm KEY KEY.pub` and remove the matching authorized_keys line (step 3).

### 2. VPS clone, state dirs, secrets

On the VPS, as USER (dedicated, no sudo):

```
R=/opt/claude-setup
git clone REPO_URL $R
mkdir -p ~/backups ~/deadman
mkdir -p ~/secrets ~/hub-restore
chmod 700 ~/backups ~/secrets
```

`/opt` needs root to create `R`; with no sudo, use `~/claude-setup` and change the path in step 3 and 4. The tokens file `~/secrets/hub-tokens.json` (mode 0600, default `RESTORE_TOKENS`) is a secret: the manager creates it by hand, copying nothing into the wiki.

Check:

```
cd $R && git log -1 --oneline
ls -ld ~/backups ~/secrets
$R/modules/restore/restore-hub \
  --preflight
```

Preflight prints one line per check and starts nothing.

Undo: `rm -rf $R ~/backups ~/deadman ~/hub-restore`, and `shred -u ~/secrets/hub-tokens.json`. Backups hold journal text: delete them on purpose.

### 3. ssh forced-command lines (both directions)

One line per key in `~/.ssh/authorized_keys`, each on ONE line in the real file. Each command below appends exactly one such line (a `printf`), so nothing is wrapped by hand. `restrict` turns off pty, forwarding and agent; the client's own command is never read (https://man.openbsd.org/sshd.8). Copy the `.pub` file to the host that holds `authorized_keys` first.

On the VPS, ship-backup to receive-backup (key: main host `ship-backup.pub`):

```
R=/opt/claude-setup
A=~/.ssh/authorized_keys
C=$R/modules/restore/receive-backup
P=$(cat ship-backup.pub)
printf '%s\n' \
  "command=\"$C\",restrict $P" >> $A
```

On the VPS, deadman pings (key: main host `deadman-ping.pub`):

```
C=$R/modules/deadman/deadman-record
P=$(cat deadman-ping.pub)
printf '%s\n' \
  "command=\"$C\",restrict $P" >> $A
```

On the main host, takeback to receive-backup-main (key: VPS `takeback.pub`; set `R` and `A` there too):

```
M=$R/modules
C=$M/restore/receive-backup-main
P=$(cat takeback.pub)
printf '%s\n' \
  "command=\"$C\",restrict $P" >> $A
```

The result is one line like `command="/opt/claude-setup/modules/restore/receive-backup",restrict ssh-ed25519 AAAA... comment`. The `\` at a line end is shell continuation, not part of the file.

Set on the main host (tick env file): `HUB_DB`, `VPS_HOST=VPS`, `SHIP_SSH_KEY=~/.ssh/ship-backup`. On the VPS for `takeback`: `MAIN_HOST=USERSERVER` and its key.

Check, from the main host (a fake or real tick; send a tiny line):

```
ssh -i $K -T USER@VPS </dev/null
tail -n 3 ~/backups/receive.log
```

An empty input should be refused by the receiver (expected, not yet run live) and no shell opens. Then `ship-backup` and check that `backup-ok` is in `~/deadman` on the VPS and a `receive-ok` line is in `receive.log`.

Undo: delete the line from authorized_keys (key stops working at once). `ssh -i $K USER@VPS true` must then be refused.

### 4. Units

The clock and hub units are drafts (`modules/clock/clock.service`, `clock.timer`, `modules/hub/claude-hub.service`, installed by `wiki/queue/1983.steps`, #1983). The two VPS user units are real (#2093): `modules/restore/units/` with the installer `modules/restore/install-vps-user-units.sh`. What is needed and where:

- hub service: main host, system unit.
- clock timer (15 min): main host, system.
- deadman-check timer (1 min): VPS, user.
- preflight timer (daily): VPS, user.
- restore-hub (on demand): VPS, no unit, run by hand.

System units (main host, #2146): the installer `modules/restore/install-main-host-units.sh` (root, idempotent) installs the clock drop-in `jobs.conf` so the tick runs `ship-backup` and the third-watcher ping, makes `/var/lib/clock/jobs` and `/var/lib/clock/ship-backup`, daemon-reloads and enables `clock.timer`. The deadman and preflight units are VPS user units (below), not main-host ones. The sudo plan is `wiki/queue/2146.steps`: eleven pinned `gsu-file` lines (ship-backup, `hub/backup.py`, the clock tick, jobs and drop-in, the installer) and one installer call. Needs the allowlist prefixes of that card first. Order: the hub install (#1983) and the clock socket fix (#2073) first, then `/etc/clock/jobs.env`, then this plan. If `jobs.env` is missing the installer still installs and prints `jobs.env missing: ship-backup will fail each tick until it exists`; the job then fails loudly on every tick and posts a pain until the file exists.

Check: each gsu-file is re-hashed, the installer ends `Done:`, `systemctl cat clock.service` shows `jobs.conf`. Undo: `sh /opt/claude-setup/modules/restore/install-main-host-units.sh --undo`.

Secrets stay manual (Needs the manager): `HUB_DB`, `VPS_HOST`, `SHIP_SSH_KEY` in `/etc/clock/jobs.env` (root, 0600).

User units (VPS): needs `loginctl enable-linger USER` once, which needs root. The installer checks it, prints that one line if linger is off, and exits 1. As the VPS user (no sudo):

```
cd ~/claude-setup/modules/restore
./install-vps-user-units.sh
```

It copies five units to `~/.config/systemd/user/`, reloads and enables `deadman-check.timer` (1 min) and `restore-preflight.timer` (daily). Safe to repeat. Secrets go in optional files (the units read them with `EnvironmentFile=-`): `~/.config/claude-vps/deadman.env` (`DEADMAN_CHANNELS` etc.) and `restore.env`, mode 0600.

A failing daily preflight starts `restore-preflight-failed.service` (OnFailure), which runs `modules/restore/alert-preflight-failed`: one alert on every deadman channel. With no channel set it exits 1 and says so.

The restore itself stays a person's command (no automatic failover): the alert text carries `modules/restore/restore-hub`.

Check: `systemctl --user list-timers` shows both timers; `systemctl --user start restore-preflight.service` runs the preflight now.

Undo: `modules/restore/install-vps-user-units.sh --undo` (user units); for system units `systemctl disable --now NAME.timer`, remove the file, `daemon-reload` (sudo).

The tick runs both through its job drop-dir `modules/clock/jobs.d/` (#2094), every tick: `ship-backup`, in the foreground (a detached child dies with the oneshot tick, #2107; the 35-min backup-stale rule needs a copy each 15-min tick) and `third-watcher-ping` (silent when its URL file is missing). The drop-in `modules/clock/clock.service.d/jobs.conf` (a draft, copy it to `/etc/systemd/system/clock.service.d/`) sets `CLOCK_JOBS_DIR` and reads host values (`HUB_DB`, `VPS_HOST`, `SHIP_SSH_KEY`) from the optional `/etc/clock/jobs.env`. The unit runs as root, so the ping URL file is root's default path (step 5) unless `jobs.env` sets `THIRD_WATCHER_URL_FILE`.

### 5. Third watcher account and secret

Decision 0159: a hosted dead man's check, option A. The manager (or the user) signs up, then:

1. Read the vendor's privacy page and status page first.
2. Create two checks named `vps` and `main-host`, grace 70 min, two alert channels (email plus the second channel).
3. Put each check's ping URL in a file on its host (a secret: never print or paste it):

```
U=~/.config/deadman
mkdir -p $U
umask 077
read -rs X
printf %s "$X" > $U/third-watcher-url
unset X
```

   Paste the URL at the silent prompt. The default path is `~/.config/deadman/third-watcher-url`, or `THIRD_WATCHER_URL_FILE`.

Check: `ls -l` shows `-rw-------`; run `modules/deadman/third-watcher-ping`; the check shows a ping on the vendor page. Then stop pings and see the alert after the grace.

Undo: delete the URL file (the ping turns itself off); delete the check on the vendor page; rotate by making a new check if the URL leaked.

Account email and address stay out of the repo.

### 6. Daily preflight

On the VPS:

```
$R/modules/restore/restore-hub \
  --preflight
```

Check: exit 0 and all lines ok. Undo: nothing to undo (starts nothing).

### 7. The real drill (X6)

Run it only in a quiet window the manager names. It stops the main hub and clock, waits for the alert, runs the restore on the VPS, and always starts the units again (a `trap`). Dry run first, no real host touched:

```
T=tests/live
bash $T/restore-drill-dry-run.sh
```

Then the real one, from a host that can ssh to both. Set these (placeholders, each line a complete command):

```
U="HUB.service CLOCK.timer"
V=/opt/claude-setup/modules/restore
rh=$V/restore-hub
S="sudo systemctl"
H="ssh USER@VPS"
export DRILL_STOP_CMD="$S stop $U"
export DRILL_START_CMD="$S start $U"
export DRILL_RESTORE_CMD="$H $rh"
export DRILL_LAST_PING_CMD="PING_CMD"
export DRILL_MAIN_EVENT_CMD="EV_CMD"
export DRILL_ALERT_DIRS="DIR1 DIR2"
bash tests/live/restore-drill.sh
```

The two sudo commands go in the sudo plan. `DRILL_LAST_PING_CMD` prints the epoch seconds of the last good ping (the `at` field of `~/deadman/ping.json` on the VPS, read over ssh). `DRILL_MAIN_EVENT_CMD` prints the main hub's last event id, run before the stop. `DRILL_ALERT_DIRS` are the file-channel dirs (`DEADMAN_CHANNELS`).

Targets: alert at most 37 min after the last ping, restored hub at most 60 min after the alert, event id behind by at most `DRILL_EVENT_LAG_MAX` (default 0). Exit 0 all met, 1 a miss, 64 bad setup. The output ends `DRILL PASSED` or `DRILL FAILED: N`.

Check: the timeline lines and `DRILL PASSED`; post them on #1728. Then `systemctl status` of the main units shows active (the trap restarted them).

Undo: if the trap says `START FAILED`, run the start command by hand. Then `modules/restore/takeback vps --go --shipped-id N` (VPS), `takeback main --go --shipped-id N` (main host) if the VPS hub took writes. Without writes `takeback` takes the `skip` path.

## Gaps between the plan and the merged scripts

- Units: only drafts for the hub and clock; none for `deadman-check` or the daily preflight (step 4).
- The hub draft runs `/opt/claude-hub/hub.py`; the plan and forced-command lines use `/opt/claude-setup`. Pick one path.
- Plan step 7 lists "exit report X1-X6" on #1728: not part of this page.
- The plan's daily `restore-verify` is not a separate script; `restore-hub --preflight` and `--drill` cover it.
- Open choices (second channel, key location) were still open in the plan; defaults used here: ntfy-style file channels, a key per job.
