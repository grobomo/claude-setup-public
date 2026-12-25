# Sudo plan: system unit with User= and MemoryMax for claude -p (#2761)
<!-- Index: Sudo plan: root system unit for claude -p, exact commands and rollback (#2761) || needs approval, NOT run -->

Part of #1728 (master plan section 16, phase 2). This page is only a plan. Nothing here was run, and no sudo was used to write it. It finishes the open check in [the in-unit spike](claude-p-in-unit-spike.md): a root-owned system unit with `User=` was not run.

Placeholders: `USER` is the user who did `claude /login`; `UID` is its numeric id. Replace both before running.

## Run it from the approval queue (#2782)

Steps 3, 4, 6 and 7 are one fixed root script, [modules/runner/probe-claude-p-system-unit.sh](../../modules/runner/probe-claude-p-system-unit.sh), queued as [wiki/queue/2782.steps](../queue/2782.steps): gsu installs it by sha256 and runs it for the worker user. It prints the 1G lines, the 64M oom-kill line and "PROBE OK", and always cleans up the unit. It writes no /tmp output file, so step 8 is not needed. The steps below stay as the by-hand version.

## What is created and removed

- Created: one transient unit `plan-claude-p.service` (in memory under `/run/systemd/transient/`, no file under `/etc`). `--collect` removes it when it ends.
- Created: output file `/tmp/plan-claude-p.out`, owned by the admin. Removed in step 8.
- No unit file under `/etc/systemd/system`, no package, no user, no config change. So no server-changelog row beyond the run itself.

## Steps (each is one complete command)

1. Check sudo works without a password.
   ```
   sudo -n true
   ```
   Why: stop early if it asks; the user decides. Check: exit 0.

2. Check the login exists for USER.
   ```
   sudo -u USER -H claude -p 'Say OK.'
   ```
   Why: baseline in a plain shell, so a unit failure is the unit's fault. Check: prints `OK`. If "Not logged in", stop: USER must run `claude /login` first.

3. Check no old unit is left.
   ```
   systemctl status plan-claude-p
   ```
   Check: "could not be found". Else do step 7 first.

4. One run under the system unit.
   Variables keep each line short.
   ```
   T=/tmp/plan-claude-p.out
   P='-p User=USER -p MemoryMax=1G'
   W='-p WorkingDirectory=/home/USER'
   S='-p MemorySwapMax=0'
   C=/usr/bin/claude
   O='--wait --pipe --collect'
   N=--unit=plan-claude-p
   R="sudo systemd-run $O $N $P $W $S"
   $R $C -p 'Say OK.' | tee $T
   ```
   Why: the same call a deployed service would make. Check: `OK`, then `Memory peak:` and `Finished with result: success`. The output is also saved in `/tmp/plan-claude-p.out`.

5. If "Not logged in", retry step 4 with this extra property.
   ```
   -p Environment=HOME=/home/USER
   ```
   If it still fails, the login lives in the environment, not a file: the real unit needs an `EnvironmentFile=` (a new card).

6. Limit test: repeat step 4 with a small limit.
   ```
   P='-p User=USER -p MemoryMax=64M'
   ```
   Why: proves the limit applies. Check: result `oom-kill` (the run is killed). Peak memory from step 4 sizes the real limit.

7. Cleanup if a unit is left.
   ```
   U=plan-claude-p
   sudo systemctl stop $U
   sudo systemctl reset-failed $U
   ```
   Check: `systemctl status plan-claude-p` says "could not be found".

8. Remove the output file.
   ```
   rm -f /tmp/plan-claude-p.out
   ```

## Rollback

Nothing persistent is created, so rollback is step 7 and step 8. If the host misbehaves during the run, `sudo systemctl kill plan-claude-p` ends it.

## Audit after the run

Compare `sudo journalctl -u plan-claude-p` and the shell history with the commands above: only steps 1 to 8 ran. Paste the `Memory peak:` and result lines in the card, and fill the "login" and "limit" results in the spike page via a new record (do not edit the spike page).

## Safety

- Time-limited sudo grant, 5 minutes is enough (one `claude -p` is a few seconds).
- The unit runs as USER, not root: root is only needed to create a system unit.
- No secrets are printed: do not run `systemctl show` with `Environment`, it can list tokens.
