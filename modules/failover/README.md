# failover: epoch authority
<!-- Index: failover epoch-authority script || stores the failover epoch in one root-free file; get, bump (compare-and-set under flock); part of #1728 -->

`epoch-authority` keeps the failover epoch in one file. It needs only Python 3, no hub, no sudo. Plan: wiki/plans/rebuild-phase-8.md (#2044).

## Parts
- `epoch-authority`: keeps the failover epoch in one file (below).
- `promote`: the VPS takes over (see "promote and fence-self").
- `fence-self`: the main host fences itself, by ssh forced command.
- `tests/`: the failover tests (`tests/failover/`, `modules/failover/tests/test_failover_master_log.sh`).
- `install-failover.sh`: root part on the main host (see "install-failover.sh").

## Commands
- Command `get`: print the epoch.
- Command `bump --from N`: if the file says N, write N+1 and print it. Else exit 4. Runs under `flock`, so two callers cannot both win. The epoch never goes down.
- Command `init N`: create the first file. Local only; refuses if a file exists.

Exit codes: 0 ok, 2 bad usage or refused command, 3 file lost, empty or damaged (never reset to 0; restore by hand from the newest backup's epoch plus one), 4 compare-and-set failed.

## First steps
Nothing else is installed yet (see "promote and fence-self" below). The one part you can set up and check now is `epoch-authority`, on the VPS as the dedicated user:

1. Copy the script: `install -m 755 epoch-authority ~/bin/`
2. Create the file: `~/bin/epoch-authority init 0` (state in `~/epoch-authority/epoch`, or set `EPOCH_FILE`).
3. Check: `~/bin/epoch-authority get` prints 0.
4. In authorized_keys, one line for the key: `command="/home/USER/bin/epoch-authority",restrict KEYTYPE KEY`
5. From the client: `ssh USER@SERVER get` prints 0; `ssh USER@SERVER bump --from 0` prints 1.
6. Keep an offline copy of the epoch file.

## Forced-command safety
With `SSH_ORIGINAL_COMMAND` set, only `get` and `bump --from N` are read (words split, strict pattern). Anything else, such as `sh -c ...` or `get; id`, exits 2 and is never run. `init` is refused over ssh.

## Tests
`python3 -I tests/failover/test_epoch_authority.py`. The race test starts two bumps with `EPOCH_HOLD_SECONDS` (test-only pause inside the lock); exactly one must win.

## promote and fence-self (#2045)
<!-- Index: Failover module (promote, fence-self) || phase 8 card 5 (#2045), plan rebuild-phase-8 -->

Nothing here is installed or run yet (plan `wiki/plans/rebuild-phase-8.md`, section 6 lists the manager steps).

- `promote` runs on the VPS. `promote --go [--old-host-off WHO]` runs eight steps (check, fence, epoch, restore, hubfence, clock, verify, announce), each idempotent, state in `promote.state`, so a re-run continues. `promote --go --abort` sets the VPS hub's role to `fenced` and stops the clock. Without `--go` nothing runs (exit 1). Exit codes: 0 promoted, 2 no usable backup, 3 old host not confirmed off, 4 epoch bump refused, 5 a check failed.
- `fence-self` runs on the main host as an ssh forced command (`command=...,restrict`). It takes no arguments, never reads `SSH_ORIGINAL_COMMAND`, stops the clock and hub units and sets `fence.role = fenced`.
- `epoch-authority` (card 4) and `restore-hub` are called through `EPOCH_AUTHORITY` and `RESTORE_HUB`, so the tests use fakes. `PROMOTE_CHECK_CMD` (the alert text carries it) has no default: the plan's check (stale ping plus an ssh probe) needs the real hosts.
- Known edge: a kill between the epoch bump and its save is adopted on the re-run (authority at the saved "from" + 1). That is safe because one promoter runs under a lock on one VPS.
- Tests: `tests/failover/test_promote.py` (fake ssh, fake restore, fake hub on a Unix socket; SIGKILL at every step).

## install-failover.sh (#2147)

- `install-failover.sh`: root part on the main host (run as a gsu-run plan line). `sh install-failover.sh [PUBKEY_FILE]` makes the `claude-fence` user and a sudoers drop-in that allows only `fence-self`, and with a key file installs the forced-command key. `sh install-failover.sh --undo` removes all of it. Re-runs are safe.

## Master log (#2934, part of #1728)

`promote` writes one level 3 line (part `alarms`, kind `failover.promoted`) when a promotion finishes, and `fence-self` writes one (`failover.fenced`) when the old hub is fenced. Both go through `tools/master-log`, best effort (`fence-self` runs as root under sudo, so there it runs the tool only when the tool and its parent directories are root-owned and not writable by others; otherwise it skips the line): a failing writer never changes an exit code, and a refused or failed run writes nothing. The rules in `modules/pain/master-log-rules/alarms.json` map both kinds to level 3.
