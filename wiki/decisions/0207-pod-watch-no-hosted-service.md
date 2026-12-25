# 0207: Pod watch: nodes watch each other, no hosted service (#2789)
<!-- Index: 0207 Pod watch: nodes watch each other, no hosted service || accepted, supersedes 0159 and the Healthchecks items of 0168 and 0171 -->
Topics: deploy-and-services security

Status: accepted 2026-12-24 (card AK of the #1728 plan). Supersedes [decision 0159](0159-third-watcher.md) (hosted third watcher) and the Healthchecks items of [0168](0168-second-channel-email-via-healthchecks.md) (email through the Healthchecks account) and [0171](0171-deadman-push-to-home-screen-app.md). [Decision 0170](0170-hc-check-per-alert-type.md) (one Healthchecks check per alert type) is moot: with no Healthchecks account there are no checks to split. The other items of those records stand. Plan: [pod-watch](../plans/watch-group.md).

## Context
Today the deadman is one pair: the main host pings, the VPS checks (modules/deadman/README.md). If both are down at once, nobody alerts. 0159 answered that with a hosted dead-man check (healthchecks.io), and 0168 reused that account for an email channel. On #1970 the user refused the hosted check: no third-party service holds our heartbeat. So the "both down" gap needs an answer made only of our own machines.

## Options
1. Hosted check (healthchecks.io or similar). Simple and off our hosts, but refused by the user (#1970).
2. Serf (HashiCorp gossip membership and failure detection). Mature, but a new daemon, a new network port and a new trust boundary for two or three nodes; failure detection is the small part we need, the rest is weight. It would need a full rule 6 review.
3. An existing peer-monitoring project (Hora, tuermer, named on the #1728 plan). Same rule 6 cost, small user bases, and our alert channels (web push to the app, GitHub) would still have to be added.
4. Extend the deadman to N peers: each node pings every other node over the forced-command ssh key it already uses, and each node runs `deadman-check` for every peer. Reuses tested code, no new software, no new port.

## Choice
Option 4: a "pod" of nodes that watch each other with the existing deadman parts. Two nodes (main host and VPS) is the MVP; a third node closes the "both down" gap without any hosted service. Deploy as normal services (systemd units as today) now; containers (Podman Quadlet) later, as a spike on the plan's Later list.

## Why
- The user refused option 1 (#1970); options 2 and 3 add software to vet and run for a job our code already does for one pair.
- Rule 6 (vet before install): option 4 installs nothing new.
- Same failure rules everywhere (35 min, latched fail, one alert per outage), already tested in tests for modules/deadman.
- Honest limit: with only two nodes, both down still alerts nobody. That is accepted until a third node exists; the plan says so plainly instead of hiding it.

## Sources
- #1970: the user refused the hosted check and the ntfy app.
- #1728: the rebuild plan, card AK (this record), AM and AN (the design).
- modules/deadman/README.md: the ping, record and check interface reused here.
- Serf: https://github.com/hashicorp/serf (project page; not installed, not reviewed under rule 6).
- Podman Quadlet: https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html (for the Later spike).
- Reddit: asked via broker (no access here); community opinion not yet checked.
