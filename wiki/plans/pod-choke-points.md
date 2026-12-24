# Plan: Pod choke points, single failure analysis (#2798)
<!-- Index: Pod choke points || shared parts where one failure silences the pod -->
Topics: deploy-and-services

Status: proposed, 2026-12-24. Docs only; nothing is installed or changed. Part of #1728. Seed: the "Later" list of [pod-watch](pod-watch.md). Decision: [0207](../decisions/0207-pod-watch-no-hosted-service.md).

## Goal
List every part all pod nodes share where one failure silences the whole pod: nobody alerts although a node is down. Each entry has five fields: the part, what fails, what the pod sees, an owner role, and a fix or an accepted risk with the reason. Roles: manager (installs, keys, config), worker (code and tests), user (accounts, phones).

## Reading the code
- Beat path: `pod-beat` runs on each node and sends `beat AT` over ssh to every peer (modules/deadman/pod-beat). The receiver's forced command `deadman-record --from NAME` writes `pod/NAME.json` (modules/deadman/deadman-record).
- Alert path: `deadman-check` compares times with a 35 min limit and delivers through the channels in `DEADMAN_CHANNELS` (modules/deadman/deadman-check, modules/deadman/channels.py).
- At the time of writing `deadman-check` reads `ping.json` only; no code reads `pod/NAME.json` to alert yet. Entry 8 covers that.

## Entries

### 1. Alert channel: web push
- Part: the web push channel, `webpush:SUBS_FILE:KEY_FILE` (modules/deadman/channels.py, decision 0171).
- What fails: the push service refuses or is down, the VAPID key is wrong, or every subscription is dead (404/410 is reported as the send error and the file is left alone).
- What the pod sees: `deadman-check` prints "webpush failed" on stderr and keeps the channel pending for retry; the other channels still send (`deliver()`, modules/deadman/README.md). The user's phone gets nothing.
- Owner: manager (key and subscription copy), user (re-subscribe the phone).
- Fix: keep at least one more channel in `DEADMAN_CHANNELS` so one failing backend never silences the pod. Accepted risk: web push stays the only phone-visible channel until another is chosen; the user refused ntfy and the hosted check (decisions 0171, 0207).

### 2. Alert channel: GitHub
- Part: the `github:TOKEN_FILE:OWNER/REPO` channel (modules/deadman/channels.py).
- What fails: token expired or revoked, GitHub API down, or the repo renamed.
- What the pod sees: same as entry 1: a stderr line, the channel stays pending, the others send. A 10 s timeout per call stops it hanging (modules/deadman/README.md).
- Owner: manager (token), worker (retry code).
- Fix: with web push as the second channel, one of the two failing is covered. Both failing at once is an accepted risk: they are independent services, and the only channel we own outright is the `file:` one, which nobody reads on a phone.

### 3. Peers list
- Part: `~/.config/claude-setup/pod-peers`, one copy per node (modules/deadman/pod-peers.example, modules/deadman/pod-beat).
- What fails: a node has a missing, old or wrong file. `pod-beat` with no file exits 0 and sends nothing; a peer missing from the file never gets beats.
- What the pod sees: nothing at the sender (exit 0 is silent). Receivers see the beat file age, once something reads it (entry 8). A node that sends to nobody looks dead to everyone.
- Owner: manager.
- Fix (planned, not built): a worker card for a check that prints the peer count and warns on an empty file. Until then the first-install test is "each peer has a fresh `pod/NAME.json`".

### 4. Key copy step
- Part: the forced-command ssh key line in each receiver's `authorized_keys` (modules/deadman/README.md, "Forced-command key").
- What fails: the key was not copied, was copied with the wrong `--from NAME`, or a key rotation reached only some nodes.
- What the pod sees: `pod-beat` prints "NAME failed (exit 255)" and exits 1 on the sender (BatchMode, no password prompt). A wrong NAME writes the beat under the wrong file, so the real sender looks stale.
- Owner: manager (a gsu step, never a worker).
- Fix: after any key change, run the beat from every node and check each receiver has a fresh file. Accepted risk: a stolen key can only record beats (README), so the cost of a bad key is a false alert, not a breach.

### 5. Hub clock
- Part: the hub clock that drives the tick, and the time used for pings (modules/clock/README.md, `HUB_CLOCK_FILE` in modules/deadman/deadman-ping and deadman-check).
- What fails: the hub stops or the clock file is stale or wrong, so no tick runs and no ping or beat is sent.
- What the pod sees: on the main host the tick exits 1 and `OnFailure=` runs `clock-failed` (modules/clock/README.md). Peers see missing pings after 35 min and alert; that is the designed answer. A clock that jumps forward makes every peer look stale at once (false alarm); a clock stuck in the past hides a real outage.
- Owner: worker (code), manager (units).
- Fix: `pod-beat` stamps with the local `time.time()`, and the receiver stores its own local `at` as well as the sender's `from_at` (modules/deadman/deadman-record), so the receiver judges age on its own clock, not the hub's. The alert code (entry 8) should use that `at`. Accepted risk: a node whose local clock is wrong still misjudges; chrony is the host's job.

### 6. A node whose own network is down
- Part: each node's own uplink.
- What fails: the node cannot reach any peer or channel.
- What the pod sees: that node sees every peer as down and would raise a false alarm, and its own alert cannot leave. The peers see it go quiet and alert (the designed case).
- Owner: worker (quorum code), manager (a third node).
- Fix: quorum check, planned for 3 or more nodes: alert only when a majority agrees (pod-watch.md, Later). With two nodes there is no majority; the "both down" limit is accepted until a third node exists (decision 0207, Why).

### 7. State directory
- Part: `DEADMAN_DIR` (default `~/deadman`) on each receiver: `ping.json`, `pod/`, `alert-state.json` (modules/deadman/deadman-record, deadman-check).
- What fails: disk full, wrong owner, a directory lost in a restore. Writes go through `write_atomic`, so a failed write leaves the old file, not half a file.
- What the pod sees: `deadman-record` exits non-zero, so the sender's beat shows as failed (entry 4 symptom). If `alert-state.json` is lost while an outage is open, one extra alert is sent: no silence, one duplicate. Lost `ping.json` means "never pinged", which `deadman-check` treats as no outage, so a wiped directory hides a real one.
- Owner: manager.
- Fix: the backup copy of the state directory plus the 35 min backup check already in `deadman-check` (`backup-ok`). Accepted risk: the wiped-directory case stays silent until the next ping; it self-heals within one beat.

### 8. The deadman-record store, with no reader
- Part: `pod/NAME.json` written by `deadman-record --from NAME` (modules/deadman/deadman-record; stored by #2791).
- What fails: nothing reads the store yet. `deadman-check` reads `ping.json` only (modules/deadman/deadman-check).
- What the pod sees: beats are recorded and never judged, so a silent peer raises no alert. This is the largest gap today.
- Owner: worker.
- Fix: a card for a pod check that reads `pod/*.json`, applies each peer's grace from the peers file, and uses the existing latch and channels. Not an accepted risk: it is the pod-watch MVP itself (pod-watch.md, Design).

### 9. The checker itself
- Part: the timer that runs `deadman-check` each minute on every node (modules/deadman/README.md, interface table).
- What fails: the timer or service is stopped or failing.
- What the pod sees: the node stops alerting for others and stops pushing `vps-ok`, so the main host's `vps-alive` returns 1 after 35 min (modules/deadman/README.md). In a pod, each peer's check watching this node is the cover.
- Owner: manager (units), worker (tests).
- Fix: every node is both beater and checker, so a dead checker is seen through its missing beat, as long as the beat sender is a separate unit from the checker. Accepted risk: if both run from one unit, one failure takes both; keep them apart.

## Phases
No buildable steps: this is an analysis. Worker cards for entries 3 and 8 are the manager's call (see Open).

## Open
- Entries 3 and 8 need worker cards; the manager decides whether to file them.
- Entry 5 assumes the alert code will use the receiver's own `at`; confirm when the pod check is written.

## Sources
- modules/deadman/README.md, deadman-check, deadman-record, deadman-ping, pod-beat, pod-peers.example, channels.py
- modules/clock/README.md
- decision 0207 (pod-watch), decision 0171 (push channel), plan pod-watch.md
- #1728, #1970, #2791
