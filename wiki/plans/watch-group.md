# Plan: Watch group, nodes watch each other (#2789)
<!-- Index: Watch group: nodes watch each other (#2789) || plan, decision 0207; two-node MVP, Later list -->
Topics: deploy-and-services

Status: building: phases 1 to 3 built, phase 4 built except #2829 (in review), 2026-12-24. Decisions: [0207](../decisions/0207-pod-watch-no-hosted-service.md), [0208](../decisions/0208-pod-watch-github-second-watcher.md). Part of #1728 (cards AK, AM, AN). Nothing here is installed; installs are manager steps.

## Goal
Every node in the watch group alerts when another node goes quiet, with no hosted service. Reuse the deadman (modules/deadman/README.md) instead of new software.

## Design (cards AM and AN, as built)
- AM, peers file: `POD_PEERS` (default `~/.config/claude-setup/group-peers`, untracked). One line per node: `NAME SSH_TARGET GRACE_MIN`. File order is the alert order. `POD_SELF` names this node. Examples use placeholders only (`USER@SERVER`).
- AM, beat: `group-beat` sends `beat AT` over ssh, with its own key, BatchMode and a connect timeout, to every other node. One stderr line per failed peer; exit 1 if any failed; exit 0 when there is no peers file.
- AM, record: `deadman-record` takes `--from NAME` only from the forced command in authorized_keys, never from stdin, and writes `pod/NAME.json` (sender time, receive time) atomically.
- AN, check: a peer is late when its last receive time is older than its GRACE_MIN. Never beaten is not an outage. Each peer has its own alert key `pod-down-NAME` and its own latch.
- AN, one alerter: the first node in file order that this node sees alive (itself counts) sends the alert; the others record and send nothing. The main host's tick ping counts as its beat, so one main-host outage gives one alert, not two.
- AN, beat after check: the check loop runs `group-beat` after the check, so a beat means "my check loop ran".
- AN, status: `deadman-check --status` prints one line per peer: name, minutes since the last beat, and ok, late or never.

## Two-node MVP
Main host and VPS watch each other: what exists today, moved onto the peers list with two entries. Done when a test with two temp directories as nodes shows: stop one node's pings, the other alerts once after 35 min, and recovers once. Known gap: both down at once still alerts nobody (decision 0207).

## Phases
1. Two-node MVP (above): peers list with main host and VPS, plus the two-temp-dir test.
   Status: built: group-beat and deadman-record (#2791), per-peer check and status line (#2793), choke-point page (#2798), how-to wiki/howto/set-up-watch-group.md (#2804). Also built: the check-group-peers warning on a missing or empty peers file (#2803), the end-to-end two-node test (#2806), main host last in group-peers docs (#2810). Phase 1 is done.
2. Quadlet spike (see Later), after phase 1 runs as normal services. Status: built: Quadlet spike page (#2817).
3. Quorum check, once 3+ nodes run. Status: built: optional quorum check (#2816), three-node drill test (#2821).
4. GitHub second watcher: closes the "both down alerts nobody" gap (decision 0208). Status: mostly built: each node edits its own beat comment (#2828, built), how-to (#2831, built), choke-point entry (#2833, built); scheduled GitHub check for stale beat comments (#2829, PR open, not merged yet). The check lives in the private board repo and alerts only.

## Watcher nodes (#2843)
A watcher node is an admin-only VPS that runs no work (no router, no workers, no hub) and joins the watch group as a normal member. It exists to watch, so a load or bug on a work node cannot silence it.
- Join: one line in every node's peers file, and the watcher's own peers file lists the others. No new code: the beat, record and check parts are the same.
- Beats in: peers send it `beat AT` over ssh with the same forced-command key (`deadman-record --from NAME`). A stolen key can only record beats.
- Checks: it runs the peer check (`deadman-check`, `check_pod`) and the GitHub check (phase 4), and alerts through its own `DEADMAN_CHANNELS`. File order puts it first, so it is the alerter whenever it is alive (the main host never takes that role).
- Board read: it may read board cards with a read-only token, to say which card a down node was on. It never writes cards. Token rotation is a manager step.
- Third node: with the main host and one work VPS it makes 3 nodes, so the quorum check (`POD_QUORUM=1`) can run.
- Cost and limit: one small VPS. It does not fix anything; it alerts only.
- Choke points it removes: see [watch-group-choke-points](watch-group-choke-points.md), "Watcher nodes": entry 6 (no majority with two nodes), entry 9 (the checker no longer shares a box with work), seed (10) in Later (a second alerter with its own channels), and the "both down" gap of decision 0207. Entries 1, 2 and 4 stay.

### Later: repair agents
- One repair key per node. Its forced command runs one fixed repair script that restarts named units: no shell, no arguments beyond a unit name from a fixed list.
- This widens the trust boundary beyond the beat key, so it is a security change and needs the user's yes. Not planned until then.
- Acceptance when the user agrees: the script is root-owned and logged, the list of units is in the script, and a test shows an unlisted unit name is refused.

## Later
- Node groups of 4-6 once there are more than 6 nodes: each group watches itself, reusing the alerter rule (first live node in file order) to pick each group's speaker.
- A2A (agent to agent protocol) only for the part that answers manager questions, not for the beat.
- A fix from GitHub (restart a node) needs a key or VPS provider token stored in GitHub. Needs the user's yes; not planned.
- Peers fixing peers needs a wider key than the forced-command beat key, so it widens the trust boundary. Needs the user's yes.
- Quadlet spike (plan: [watch-group-quadlet-spike](watch-group-quadlet-spike.md), #2817): run the deadman parts as Podman Quadlet units ("containers later", decision 0207). Spike only after the MVP runs as normal services.
- Quorum check once 3+ nodes run: alert only when a majority agrees a node is down, so one node with a broken network does not raise false alarms.
- Single choke point analysis (seed), low priority: after the MVP. List every part all nodes share, where one failure silences the whole watch group. Seed list: (1) the main host (hub, router, secretary, comms-app and clock on one box); (2) GitHub; (3) the Anthropic account and its limits; (4) the phone push service; (5) the app domain and its TLS cert; (6) the hub database and the private wiki (not in git); (7) single copies of keys and secrets; (8) one VPS provider; (9) the user as the only gsu approver; (10) the alerter node whose channels fail; (11) the peers file and the key copy step; (12) a node whose own network is down, which sees every peer as down (quorum answers it). Each entry gets an owner and a fix or an accepted risk.
