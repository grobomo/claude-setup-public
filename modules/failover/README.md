# failover: epoch authority
<!-- Index: failover epoch-authority script || stores the failover epoch in one root-free file; get, bump (compare-and-set under flock); part of #1728 -->

`epoch-authority` keeps the failover epoch in one file. It needs only Python 3, no hub, no sudo. Plan: wiki/plans/rebuild-phase-8.md (#2044).

## Commands
- `get`: print the epoch.
- `bump --from N`: if the file says N, write N+1 and print it. Else exit 4. Runs under `flock`, so two callers cannot both win. The epoch never goes down.
- `init N`: create the first file. Local only; refuses if a file exists.

Exit codes: 0 ok, 2 bad usage or refused command, 3 file lost, empty or damaged (never reset to 0; restore by hand from the newest backup's epoch plus one), 4 compare-and-set failed.

## First-time steps (on the VPS, as the dedicated user)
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
