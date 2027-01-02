# modules/deadman: dead man's switch (#1784)
<!-- Index: modules/deadman README || ping, check, two channels, forced-command key; plan rebuild-phase-2 step 3 -->

Plan: wiki/plans/rebuild-phase-2.md, sections 4 and "Phases" step 3. Stdlib Python. Nothing here is installed or wired into live settings (Phase 5 does that; step 7 lists the manager's install steps).

## Parts
- `deadman-ping`: main host, sends a ping or a failure.
- `deadman-record`: VPS forced command, stores one ping line.
- `pod-beat`: old name of `group-beat` (#2850), a wrapper that maps POD_* env and runs it; see decision 0209.
- `check-pod-peers`: old name of `check-group-peers` (#2850), a wrapper like `pod-beat`.
- `group-beat`: group node, sends a beat to every other peer over ssh (#1728).
- `github-beat`: group node, run after `group-beat`: edits this node's own GitHub comment to `beat NAME AT` (PATCH issues/comments/ID, #2828). Config, untracked: `~/.config/claude-setup/github-beat` (env `GROUP_GITHUB_BEAT`), one line `TOKEN_FILE OWNER/REPO COMMENT_ID`; NAME is `GROUP_SELF`. Token and HTTP come from `channels.py`, so a 401/403 prints the same check-the-token hint. No config: exit 0, no call. A failure: one stderr line, exit 1.
- `github/`: the scheduled GitHub check (#2829): a workflow template (`group-watch.yml.template`, not installed) runs `check-beat-comments.py` every 15 min and opens an alert issue for a node whose beat comment is older than 45 min; see its README. It finds a node's comment by the `<!-- beat:NAME -->` marker, so `github-beat` must keep it (known gap in wiki/howto/set-up-watch-group-github.md).
- `group-peers.example`: sample peers file for `group-beat` (copy it, untracked). File order is the alert order: the first live VPS alerts. The main host (GROUP_MAIN) only beats and never takes the alerter role for another node (deadman-check), so list it last.
- Quorum (#2816, off by default): set `GROUP_QUORUM=1` for `deadman-check` and `group-beat` on every node, all at once (an older `deadman-record` refuses the longer beat line). With 3+ nodes besides the main host, a peer is alerted only when a majority of the other nodes see it late: each beat carries the sender's late list (`beat AT late=b,c`, kept in `group/NAME.json`), so a node with a broken network, which sees every peer late, raises nothing. Cost: if most nodes really fail at once, the last one left stays silent. With fewer nodes the setting is ignored.
- `group-beat.service.draft`: draft user unit that runs the group beat, apart from the checker unit (#2819). Not installed.
- `group-beat.timer.draft`: draft user timer, beats every 5 min (#2819). Not installed.
- `group-check.service.draft`: draft user unit that runs the group check loop, the check before the beat (#2832). Not installed.
- `group-check.timer.draft`: draft user timer for the check loop (#2832). Not installed.
- `check-group-peers`: warns (exit 1, one stderr line) when the peers file is missing, empty, has a bad line or lacks GROUP_SELF; else prints `peers: N (names)` (#2803).
- `write-deadman-github-token`: main host, you type a GitHub token; it reaches the VPS as `~/.config/claude-vps/github-token` (0600) on ssh stdin, never in argv (#3570).
- `write-deadman-config`: main host (#3791), copies the VPS target and repo path from the root-readable sysadmin inventory `/etc/claude-sysadmin-inventory` (`VPS_TARGET=`, `VPS_REPO=`; no prompt, decision 0337, #4732) to the root-owned private file `/etc/claude-deadman.conf` (0600); the three scripts below read it, because gsu steps run under `env -i`
- `copy-push-signing-key`: main host, copies the comms app user's `STATE_DIR/vapid-private.pem` (read as that user, PLANUSER from `/etc/claude-sudo-window.conf`) to `~/.config/claude-vps/vapid-private.pem` (0600) on ssh stdin; no key there: exit 1, no ssh; a symlink source is refused
- `install-deadman-ping-key`: main host, appends the one forced-command line for `~/.ssh/deadman-ping.pub` to the VPS `authorized_keys` over ssh, once (#3563). Target from arg 1 or `DEADMAN_HOST`; `DEADMAN_VPS_REPO` is the repo path on the VPS. Only ed25519; bad input exits 2 with no ssh call.
- `deadman-subs-record`: VPS forced command, stores the push subscriptions.
- `deadman-check`: VPS timer job, alerts or recovers.
- `channels.py`: the alert backends (file, webpush, github, hc).
- `send-push-subs`: main host, sends the push subscriptions when they change.
- `send-push-subs.service`: draft unit that runs it once.
- `send-push-subs.path`: draft unit that starts it when the file changes.
- `tests/`: shell and Python tests for the parts above, e.g. `test_deadman_master_log.sh` (#2933).
- clock job `modules/clock/jobs.d/send-push-subs`: runs it every 4 ticks (about 1 h, #2524).

## Interface (fixed here; the tick, the failed-unit and the watchdog use it)

| call | where | does |
|------|-------|------|
| `deadman-ping ok` | main host, each good tick | records "alive" with hub time |
| `deadman-ping fail` | main host, `clock-failed` and the watchdog (repair failed or capped) | records a latched failure |
| `deadman-ping repair-ok` | main host, after a repair run succeeded | clears the latch |
| `deadman-ping vps-alive` | main host, watchdog check | exit 0 if the VPS check pushed `vps-ok` in the last 35 min, else 1 |
| `deadman-record` | VPS (and main host for `vps-ok`), the forced command | stores one stdin line; see below |
| `deadman-subs-record` | VPS, its own forced command (#2078) | replaces the `webpush:` SUBS_FILE copy from one checked JSON list on stdin |
| `send-push-subs` | main host, `.path` (draft) + hourly clock job | sends the app's `push-subs.json` when its sha256 changed |
| `deadman-check` | VPS, timer each minute | alerts or recovers, then pushes `vps-ok NOW` |

Other files: `send-push-subs.service` runs `send-push-subs` once; `send-push-subs.path` starts it when `push-subs.json` changes (drafts, not installed); the clock job `send-push-subs` retries it each hour (#2524).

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

Second key, second forced command (`deadman-subs-record`, decision 0171): reads at most 64 KiB, a JSON list of 1..20 entries of exactly `{endpoint: https://..., keys: {p256dh, auth}}` (base64url). Anything else exits 2 and the old file stays; an empty list is refused because it would silence the push. The file is written 0600 through a fresh temp file that never follows a symlink. Tests: `tests/deadman/test_subs_copy.py`.

## Channels (`channels.py`)

One interface, `Channel.send(kind, text, key, topic=None)`. Four backends (file, webpush, github, hc), set in `DEADMAN_CHANNELS` (comma separated):

Example (one line in the unit): `DEADMAN_CHANNELS=file:/var/lib/deadman/out,hc:/home/U/.config/deadman/hc-url,github:/home/U/.config/deadman/gh-token:OWNER/REPO`.

`file:DIR` writes a file per alert. `webpush:SUBS_FILE:KEY_FILE` (the deadman's push, decision 0171) sends one Web Push per alert and per recovered to the home-screen app, from the VPS: SUBS_FILE is a copy of the app's `push-subs.json`, KEY_FILE the VAPID private key (both mode 0600). It reuses the comms app's encrypt and VAPID code (`modules/comms-app/deadline_push.py`). A 404/410 reply (dead subscription) is reported as the send error; the file is left alone. `github:TOKEN_FILE:OWNER/REPO` opens one issue per key (a hidden marker in the body stops a retry opening a twin); recovered comments and closes it. It uses the REST API through urllib, base `DEADMAN_GITHUB_API` (default `https://api.github.com`). `hc:` (the hosted check) was removed (#2790, group-watch decision): an entry starting with `hc:` is refused with one stderr line and `deadman-check` exits 2; it is never dropped silently.

`ntfy:` was removed (decision 0171): a spec with it fails with an error, it is never skipped.

Secret files are read at send time and refused if a symlink, not owned by the running user, or group/other readable; the secret never appears in an error. Each HTTP call times out at 10 s. One failing backend never stops the others (`deliver()`).

Tests: `bash tests/test_deadman.sh` (unit tests, scenarios `deadman-stopped-clock` for E4 and `vps-stopped`, two mutations).

## What can push (#2727)

Only deadman alerts (and their recovered notices) reach a push channel, per the master plan R23 badge rule. Hub messages never do: no file under `modules/` outside `modules/hub` and `modules/clock` reads `/messages` and also calls a channel or the Web Push code. The push code reads only `deadline-events.jsonl` (comms app) and the deadman state, never the hub. Test: `python3 -I tests/deadman/test_push_reads_no_hub_messages.py` (it also pins the list of push-capable files, so a new sender fails until reviewed).

## First steps

Nothing is installed. Run the check first:

```
T=tests/deadman
python3 -I $T/test_channels.py
```

Expected: the tests end with "OK". Then
read the interface table above.

## Master log (#2933)
When a group peer goes late, `deadman-check` writes one `alarms` line
`alarm.peer_silent` (level 2); when it beats again, one `alarm.cleared`
(level 1). Only on the change, not every run. Best effort: a failing
master-log never changes the exit code or the push alerts. Test:
`tests/test_deadman_master_log.sh`.
