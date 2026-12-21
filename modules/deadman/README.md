# modules/deadman: dead man's switch (#1784)
<!-- Index: modules/deadman README || ping, check, two channels, forced-command key; plan rebuild-phase-2 step 3 -->

Plan: wiki/plans/rebuild-phase-2.md, sections 4 and "Phases" step 3. Stdlib Python. Nothing here is installed or wired into live settings (Phase 5 does that; step 7 lists the manager's install steps).

## Interface (fixed here; the tick, the failed-unit and the watchdog use it)

| call | where | does |
|------|-------|------|
| `deadman-ping ok` | main host, each good tick | records "alive" with hub time |
| `deadman-ping fail` | main host, `clock-failed` and the watchdog (repair failed or capped) | records a latched failure |
| `deadman-ping repair-ok` | main host, after a repair run succeeded | clears the latch |
| `deadman-ping vps-alive` | main host, watchdog check | exit 0 if the VPS check pushed `vps-ok` in the last 35 min, else 1 |
| `deadman-record` | VPS (and main host for `vps-ok`), the forced command | stores one stdin line; see below |
| `deadman-check` | VPS, timer each minute | alerts or recovers, then pushes `vps-ok NOW` |

A ping that cannot be sent exits 1 with one line on stderr: the missing ping is the signal. `--at SECONDS` overrides the time (default: hub time from `HUB_CLOCK_FILE` or the local clock).

## Rules of the check

- Alert when the last ping is older than 35 min (so 36 to 37 min after the last good ping with a 1-min timer) or the latched `failed` flag is set. A good `ok` ping does not clear `failed`: only `repair-ok` or an empty file `reset` in the state directory does (E8).
- One alert per outage on every channel, one "recovered" note afterwards. A channel that failed is retried on the next run; a failing channel never stops the others (`channels.deliver`).
- Never pinged (no `ping.json`) is not an outage: a fresh install must not alert.

## Forced-command key (the only thing a stolen key can do)

On the receiving host, one line per sender in `~/.ssh/authorized_keys` (OpenSSH `sshd(8)`, AUTHORIZED_KEYS FILE FORMAT):

- Options field: `command="/opt/claude-setup/modules/deadman/deadman-record",restrict`
- Then the key type, the key and a comment, as usual: `ssh-ed25519 AAAA... deadman-ping`
- All on one line, options first, one space before the key type.

`restrict` switches off pty, port, agent and X11 forwarding. The command the client asks for (`SSH_ORIGINAL_COMMAND`) is never read. `deadman-record` reads one line from stdin: `ping ok|fail|repair-ok SECONDS` or `vps-ok SECONDS`; anything else exits 2 and writes nothing. The sender sets `DEADMAN_SEND_CMD` to `ssh -T -o BatchMode=yes HOST` (default, host from `DEADMAN_HOST`). A test (`tests/deadman/test_channels.py`) sets `SSH_ORIGINAL_COMMAND` to a shell command and shows it does not run.

## Channels (`channels.py`)

One interface, `Channel.send(kind, text, key)`. Built here: the file backend (`DEADMAN_CHANNELS=file:DIR,file:DIR2`), used by the tests. Open (step 3b, depends on the manager's pick on #1728): the GitHub backend (issue in the project repo, needs the VPS token) and the second channel, ntfy recommended. The ntfy pick still needs a decision record and a rule 6 review; neither is written here.

Tests: `bash tests/test_deadman.sh` (unit tests, scenarios `deadman-stopped-clock` for E4 and `vps-stopped`, two mutations).
