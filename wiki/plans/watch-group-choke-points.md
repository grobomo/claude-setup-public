# Plan: Watch group choke points, single failure analysis (#2798)
<!-- Index: Watch group choke points || shared parts where one failure silences the watch group -->
Topics: deploy-and-services

Status: proposed, 2026-12-24; entry 3 fix built (#2803, #2823), entry 6 fix built (#2816). Docs only; nothing is installed or changed. Part of #1728. Seed: the "Later" list of [watch-group](watch-group.md). Decision: [0207](../decisions/0207-pod-watch-no-hosted-service.md).

## Goal
List every part all watch group nodes share where one failure silences the whole watch group: nobody alerts although a node is down. Each entry has five fields: the part, what fails, what the watch group sees, an owner role, and a fix or an accepted risk with the reason. Roles: manager (installs, keys, config), worker (code and tests), user (accounts, phones).

## Reading the code
- Beat path: `group-beat` runs on each node and sends `beat AT` over ssh to every peer (modules/deadman/group-beat). The receiver's forced command `deadman-record --from NAME` writes `pod/NAME.json` (modules/deadman/deadman-record).
- Alert path: `deadman-check` compares times with a 35 min limit and delivers through the channels in `DEADMAN_CHANNELS` (modules/deadman/deadman-check, modules/deadman/channels.py).
- Group check (#2793): `check_pod` in `deadman-check` reads `pod/NAME.json` for each peer in the peers file and alerts through the same channels (modules/deadman/deadman-check, `check_pod`, `last_beat`, `pod_status`). Entry 8 has the details.

## Entries

### 1. Alert channel: web push
- Part: the web push channel, `webpush:SUBS_FILE:KEY_FILE` (modules/deadman/channels.py, decision 0171).
- What fails: the push service refuses or is down, the VAPID key is wrong, or every subscription is dead (404/410 is reported as the send error and the file is left alone).
- What the group sees: `deadman-check` prints "webpush failed" on stderr and keeps the channel pending for retry; the other channels still send (`deliver()`, modules/deadman/README.md). The user's phone gets nothing.
- Owner: manager (key and subscription copy), user (re-subscribe the phone).
- Fix: keep at least one more channel in `DEADMAN_CHANNELS` so one failing backend never silences the watch group. Accepted risk: web push stays the only phone-visible channel until another is chosen; the user refused ntfy and the hosted check (decisions 0171, 0207).

### 2. Alert channel: GitHub
- Part: the `github:TOKEN_FILE:OWNER/REPO` channel (modules/deadman/channels.py).
- What fails: token expired or revoked, GitHub API down, or the repo renamed.
- What the group sees: same as entry 1: a stderr line, the channel stays pending, the others send. A 10 s timeout per call stops it hanging (modules/deadman/README.md).
- Owner: manager (token), worker (retry code).
- GitHub also watches now (phase 4 of [watch-group](watch-group.md), decision 0208): a scheduled check in the private board repo alerts when the nodes' beat comments go stale. It lives there, not in a public repo, because GitHub disables scheduled workflows in public repos after 60 days without activity and its logs would show node names. It alerts only; it fixes nothing.
- Fix: with web push as the second channel, one of the two failing is covered. Both failing at once is an accepted risk: they are independent services, and the only channel we own outright is the `file:` one, which nobody reads on a phone.

### 3. Peers list
- Part: `~/.config/claude-setup/group-peers`, one copy per node (modules/deadman/group-peers.example, modules/deadman/group-beat).
- What fails: a node has a missing, old or wrong file. `group-beat` with no file exits 0 and sends nothing; a peer missing from the file never gets beats.
- What the group sees: nothing at the sender (exit 0 is silent). Receivers see the beat file age through `check_pod` (entry 8); a peer that never beat is `never`, not an outage (`pod_status`, `check_pod` docstring). A node that sends to nobody looks dead to everyone.
- Owner: manager.
- Fix (built, #2803): `modules/deadman/check-group-peers` prints the peer count and warns on an empty file; #2823 added the refusal of a duplicate peer name. The first-install test "each peer has a fresh `pod/NAME.json`" still holds.

### 4. Key copy step
- Part: the forced-command ssh key line in each receiver's `authorized_keys` (modules/deadman/README.md, "Forced-command key").
- What fails: the key was not copied, was copied with the wrong `--from NAME`, or a key rotation reached only some nodes.
- What the group sees: `group-beat` prints "NAME failed (exit 255)" and exits 1 on the sender (BatchMode, no password prompt). A wrong NAME writes the beat under the wrong file, so the real sender looks stale.
- Owner: manager (a gsu step, never a worker).
- Fix: after any key change, run the beat from every node and check each receiver has a fresh file. Accepted risk: a stolen key can only record beats (README), so the cost of a bad key is a false alert, not a breach.

### 5. Hub clock
- Part: the hub clock that drives the tick, and the time used for pings (modules/clock/README.md, `HUB_CLOCK_FILE` in modules/deadman/deadman-ping and deadman-check).
- What fails: the hub stops or the clock file is stale or wrong, so no tick runs and no ping or beat is sent.
- What the group sees: on the main host the tick exits 1 and `OnFailure=` runs `clock-failed` (modules/clock/README.md). Peers see missing pings after 35 min and alert; that is the designed answer. A clock that jumps forward makes every peer look stale at once (false alarm); a clock stuck in the past hides a real outage.
- Owner: worker (code), manager (units).
- Fix: `group-beat` stamps with the local `time.time()`, and the receiver stores its own local `at` as well as the sender's `from_at` (modules/deadman/deadman-record), so the receiver judges age on its own clock, not the hub's. The watch group check does: `last_beat` reads only the stored `at`, never `from_at` (modules/deadman/deadman-check, `last_beat`). Accepted risk: a node whose local clock is wrong still misjudges; chrony is the host's job.

### 6. A node whose own network is down
- Part: each node's own uplink.
- What fails: the node cannot reach any peer or channel.
- What the group sees: that node sees every peer as down and would raise a false alarm, and its own alert cannot leave. The peers see it go quiet and alert (the designed case).
- Owner: worker (quorum code), manager (a third node).
- Fix (built, #2816): the quorum check in `modules/deadman/deadman-check` (`quorum_agrees`, `POD_QUORUM=1`, 3 or more nodes): alert only when a majority agrees. With two nodes there is no majority; the "both down" limit is accepted until a third node exists (decision 0207, Why).

### 7. State directory
- Part: `DEADMAN_DIR` (default `~/deadman`) on each receiver: `ping.json`, `pod/`, `alert-state.json` (modules/deadman/deadman-record, deadman-check).
- What fails: disk full, wrong owner, a directory lost in a restore. Writes go through `write_atomic`, so a failed write leaves the old file, not half a file.
- What the group sees: `deadman-record` exits non-zero, so the sender's beat shows as failed (entry 4 symptom). If `alert-state.json` is lost while an outage is open, one extra alert is sent: no silence, one duplicate. Lost `ping.json` means "never pinged", which `deadman-check` treats as no outage, so a wiped directory hides a real one.
- Owner: manager.
- Fix: the backup copy of the state directory plus the 35 min backup check already in `deadman-check` (`backup-ok`). Accepted risk: the wiped-directory case stays silent until the next ping; it self-heals within one beat.

### 8. The deadman-record store and its reader (built, #2793)
- Part: `pod/NAME.json` written by `deadman-record --from NAME` (modules/deadman/deadman-record; stored by #2791), read by `check_pod` in modules/deadman/deadman-check (#2793).
- What fails: a reader bug or a bad peers file. A bad `GRACE_MIN` is reported on stderr (`pod_peers`); no peers file means no watch group (`pod_peers`, `check_pod` returns early).
- What the group sees: built. `last_beat` reads `pod/NAME.json`, and for the main host (`POD_MAIN`, default `main`) its tick `ping.json` counts as its beat. `pod_status` marks each peer `ok`, `late` (older than that peer's own grace from the peers file) or `never`. `check_pod` keeps one latch per peer (`pod-state/NAME.json`, key `pod-down-NAME`) and sends a recovery when the peer beats again.
- One alerter: `check_pod` picks the first node in file order that this node sees alive (itself counts, the main host never takes the role); the others record the outage and send nothing. The main host gets no pod alert, since the ping alert covers it (`check_pod` docstring and the `alerter =` line).
- Status: `deadman-check --status` prints one line per peer, `NAME MINUTES STATE` (`main`, the `--status` branch).
- Owner: worker.
- Fix: done by #2793. Left open: the quorum case (entry 6).

### 9. The checker itself
- Part: the timer that runs `deadman-check` each minute on every node (modules/deadman/README.md, interface table).
- What fails: the timer or service is stopped or failing.
- What the group sees: the node stops alerting for others and stops pushing `vps-ok`, so the main host's `vps-alive` returns 1 after 35 min (modules/deadman/README.md). In a watch group, each peer's check watching this node is the cover.
- Owner: manager (units), worker (tests).
- Fix: every node is both beater and checker, so a dead checker is seen through its missing beat, as long as the beat sender is a separate unit from the checker. Accepted risk: if both run from one unit, one failure takes both; keep them apart.
- Tested: by tests/deadman/test_pod_three_nodes_drill.py (#2821). Node c stops beating: after 35 min exactly one live node (the first in file order, never the main host) alerts once, and c recovers once on its next beat. Then node a's checker stops while its beat goes on: no alert about a or b.

### 10. The GitHub check itself (phase 4, decision 0208)
- Part: the scheduled workflow in the private board repo that alerts when the nodes' beat comments go stale, and the beat comments the nodes edit ([watch-group](watch-group.md) phase 4). Not built yet; this entry says what the build must cover.
- What fails:
  - A scheduled run is dropped or delayed. GitHub says runs can be delayed at busy times (the start of the hour is worst) and that a run may be dropped under high load: https://docs.github.com/en/actions/writing-workflows/choosing-when-your-workflow-runs/events-that-trigger-workflows#schedule
  - The schedule stops by itself. In a public repo GitHub disables scheduled workflows after 60 days without repo activity (same page). The check lives in the private repo for this reason (decision 0208), so it does not apply there, but a private repo can still be disabled by hand.
  - The interval is too short. The smallest schedule is every 5 minutes (same page), so the check never sees an outage faster than that; with the 35 min limit this is fine.
  - The token a node uses to edit its beat comment is revoked or expired. The comment goes stale and the check alerts about a healthy node: a false alarm, not silence.
  - The workflow file is removed or broken (a bad merge, a rename, a YAML error). No run happens and nothing complains.
- What the group sees: nothing for the last two. A dropped or disabled run leaves no failure; GitHub sends no mail for a run that never started. A revoked node token shows as a stale comment, so it is loud. The nodes themselves see nothing, since the check is the part that is meant to cover them.
- Owner: manager (workflow file, token rotation), worker (the check's code and test), user (reads the alert).
- Fix:
  - Each run leaves a visible trace: it edits one "last checked AT" comment (or writes a one-line run summary) even when all is well. Whoever opens the Actions tab or the comment sees the age of the last run. A run that does not happen is then a gap in that list, which the manager or user can see (a person, not a machine).
  - The check treats a beat comment older than the limit plus one dropped run (limit + 10 min) as late, so one delayed run is no false alarm; two missed runs still alert.
  - A token that fails to edit makes the node's `group-beat` GitHub step exit non-zero and print the HTTP status ("check the token", as the channels do, #2822), so a revoked token shows on the node first.
  - Keep the workflow file in the protected paths so a removal needs a reviewed change.
- Accepted risks: a dropped or disabled run with nobody reading the Actions tab stays silent (this is the second watcher, not a third; the first watcher is the nodes' own check, entry 8). We take it because a third watcher would need a hosted service the user refused (#1970, decision 0207). The 5 min minimum is accepted for the same reason as the 35 min limit.

## Watcher nodes (#2843)
An admin-only watcher VPS (plan: [watch-group](watch-group.md), "Watcher nodes") removes or shrinks these entries:
- Entry 6: it is the third node, so a majority exists and one node with a broken network raises no false alarm.
- Entry 9: its checker shares no box with work, so work load cannot stop it. Keep the beat and check as separate units.
- Entry 10: a second place that reads the beat comments, with its own channels.
- Seed (10), the alerter whose channels fail: it has its own `DEADMAN_CHANNELS`, so one node's broken channel no longer decides.
- The "both nodes down alerts nobody" limit (decision 0207): it stays alive when both work nodes are down.
It does not remove entries 1, 2, 4, 5 or 7, and it adds one of its own: it is a new single alerter, so its provider, its key copy and its channels are choke points too (the same fixes apply). Repair agents (one repair key per node, one fixed script, no shell) widen the trust boundary and need the user's yes first.

## Phases
No buildable steps: this is an analysis. Entry 10 lists what the phase 4 build must cover. Entry 8 is built (#2793); entry 3 is built too (#2803, #2823).

## Open
- Nothing open on entry 3.
- Entry 10 is a design note for phase 4; its fixes become acceptance lines on those cards.

## Sources
- modules/deadman/README.md, deadman-check, deadman-record, deadman-ping, group-beat, group-peers.example, channels.py
- modules/clock/README.md
- decision 0207 (watch group), decision 0171 (push channel), plan watch-group.md
- GitHub docs on the schedule event (entry 10), cited by URL there
- #1728, #1970, #2822, #2833, #2791, #2793
