# Install failover (epoch fence and promotion)
<!-- Index: Install failover || Phase 8 card 8: manager steps with check and undo, and the failover drill (#2072, part of #1728) -->
Topics: deploy-and-services testing

Source: wiki/plans/rebuild-phase-8.md (sections 3, 5, 6), modules/failover/README.md, tests/live/failover-drill.sh, wiki/howto/install-vps-restore.md. Nothing here is installed yet: every step below is a manager step (the VPS, sudo, a key, the provider console).

Placeholders: `VPS` the VPS host, `MAIN` the main host, `USERSERVER` the main host login. Real values only on the hosts, never in the wiki or a PR. Do the Phase 7 restore install first (wiki/howto/install-vps-restore.md): promote reuses `restore-hub`.

## What each part does

- `epoch-authority` (VPS): one file holds the failover epoch. `get` prints it, `bump --from N` makes N+1 (compare-and-set under a lock). Never goes down.
- `promote` (VPS): with `--go`, fences the old host, takes epoch N+1, restores the hub, starts the clock, checks, announces. A re-run continues.
- `fence-self` (main host, ssh forced command): stops the clock and hub, sets the hub role to `fenced`.
- `tests/live/failover-drill.sh`: the real drill (X-F6). `failover-drill-dry-run.sh` runs it on fakes.

Order: 1 epoch authority, 2 keys, 3 fence-self, 4 console power-off, 5 secrets, 6 dry run, 7 drill.

## Needs the manager

Every step has a Check and an Undo. Sudo steps need a sudo plan first (the exact commands, written before the grant). Names and paths are from the plan; if a script differs, the script wins.

### 1. VPS: epoch authority

Run on the VPS:

```
R=/opt/claude-setup
S=$R/modules/failover
D=/var/lib/claude-fence
B=/usr/local/bin
sudo useradd -r -m -s /bin/bash fence
sudo install -d -m 0700 -o fence $D
sudo install -m 0755 \
  $S/epoch-authority $B/
echo 1 | sudo -u fence tee $D/epoch
sudo chmod 0600 $D/epoch
```

The first epoch is 1 on the main hub too: one `POST /fence/promote` after the hub runs the fence migration.

Check:

```
E=EPOCH_FILE=$D/epoch
sudo -u fence env $E \
  $B/epoch-authority get
```

Expect `1`. Undo: `sudo userdel -r fence`, `sudo rm $B/epoch-authority`.

### 2. VPS: one key per job

Decision 0161, pattern c. Make two keys (main host: `epoch-main`; your phone: `promote-phone`):

```
ssh-keygen -t ed25519 -N "" \
  -f ~/.ssh/epoch-main
```

In the dedicated user's `authorized_keys`, one forced-command line per key. The lines are wrapped here for the phone; each is one line in the file:

```
command="/usr/local/bin/
epoch-authority",restrict
ssh-ed25519 AAAA... epoch-main

command="/opt/claude-setup/
modules/failover/promote",
restrict
ssh-ed25519 AAAA... promote-phone
```

Check: from the key's host, `ssh fence@VPS get` prints `1`; `ssh fence@VPS id` is refused (exit 2). Undo: delete the line.

### 3. Main host: fence-self

Install path: the steps file `wiki/queue/2147.steps` (#2147). After its merge the card goes to Pending approval; the approval runs the pinned plan. It pins `fence-self` and `install-failover.sh` into `/opt/claude-setup/modules/failover` (root-owned) and runs the installer. The installer makes the system user `claude-fence` and `/etc/sudoers.d/claude-fence` (checked with `visudo -cf`): that user may run only `fence-self` as root. The user has no key yet, so nobody can log in.

Then the key (a public key, not a secret, but it comes from the VPS): on the VPS make the key the main host's fence call uses (`ssh-keygen -t ed25519 -N ""`), copy its `.pub` line to the main host as a file, and make a second sudo plan with one line: `/opt/claude-setup/modules/failover/install-failover.sh PUBKEY_FILE`. The installer writes `command="sudo -n .../fence-self",restrict KEY` into a root-owned `authorized_keys`. Re-running with another key replaces the line. Only `ssh-ed25519` and `ecdsa-sha2-nistp256` lines without options are accepted.

Write the sudo plan first (the exact lines). Check: the installer ends `Done:`; `sudo visudo -c` is ok; from the VPS, `ssh -T claude-fence@MAIN` stops the two units and `fence.role` reads `fenced`; any other command over that key does the same one thing. Undo: `install-failover.sh --undo` (sudoers, key, user, home).

On SELinux enforcing hosts sshd must be able to read an `authorized_keys` file under `/var/lib`. The live ssh test above is the check; if it is refused, look at `ausearch -m avc -ts recent`.

### 4. Provider console power-off

Confirm that the main host can be powered off from the VPS provider's panel or API, and write the steps here (no secrets, no host names). This is the only fence that works on a partitioned host. Test it once in a quiet hour. Promotion waits for `--old-host-off WHO` when ssh cannot reach the old host (decided 2026-12-22: no promotion until the old host is confirmed off).

### 5. Secrets

The key pairs, and an offline copy of the epoch file. Never in a PR or the wiki.

### 6. Dry run (no manager needed)

```
bash tests/live/\
failover-drill-dry-run.sh
```

Expect `ok: failover drill dry run`. It runs the drill on fakes: pass, slow promotion (fails), kill mid-wait (units restart), epoch not bumped (fails). No host, no sudo.

### 7. The real drill (X-F6)

Status: **waiting for the manager.** Not run. It stops the main host's units for about an hour, so pick a quiet time and write a sudo plan first.

Set the variables (placeholders; the header of the script explains each):

```
export DRILL_STOP_CMD="sudo \
systemctl stop clock.timer \
claude-hub.service"
export DRILL_START_CMD="sudo \
systemctl start claude-hub.service \
clock.timer"
```

Then `DRILL_LAST_PING_CMD`, `DRILL_EPOCH_CMD` (`ssh fence@VPS get`), `DRILL_PROMOTE_CMD` (`ssh promote@VPS promote --go --old-host-off WHO`), `DRILL_STALE_CMD` (one write with the old epoch, must be refused) and `DRILL_ALERT_DIRS`. Run `bash tests/live/failover-drill.sh`.

Targets: alert at most 37 min after the last ping; promoted at most 60 min after the alert; epoch exactly +1; stale write refused. A trap starts the main units again on any exit, but the old hub is fenced after a promotion: run `takeback` (Phase 7 section 5, bumps the epoch again) before it takes writes. Record the timeline on #1728.

