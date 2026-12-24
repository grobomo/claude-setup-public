# Plan: Pod watch, nodes watch each other (#2789)
<!-- Index: Pod watch: nodes watch each other (#2789) || plan, decision 0207; two-node MVP, Later list -->
Topics: deploy-and-services

Status: proposed, 2026-12-24. Decision: [0207](../decisions/0207-pod-watch-no-hosted-service.md). Part of #1728 (cards AK, AM, AN). Nothing here is installed; installs are manager steps.

## Goal
Every node in the pod alerts when another node goes quiet, with no hosted service. Reuse the deadman (modules/deadman/README.md) instead of new software.

## Design (cards AM and AN)
- AM, peers list: one config file lists the pod's nodes (name, ssh target, forced-command key). Placeholders only in the repo (`USER@SERVER`); real values in an untracked file.
- AM, ping: each good tick, `deadman-ping ok` sends to every peer in the list, not only to the VPS. A peer that cannot be reached is skipped with one stderr line; the missing ping is its signal.
- AN, check: each node runs `deadman-check` once per peer, with one state directory per peer, so outages, the latch and "recovered" notes stay separate. Same rules: 35 min, latched fail, one alert per outage per channel.
- AN, alert: any node that sees a peer quiet sends through the existing channels (web push to the app, GitHub). Two nodes that both see a third one down both alert; one duplicate is better than silence.

## Two-node MVP
Main host and VPS watch each other: what exists today, moved onto the peers list with two entries. Done when a test with two temp directories as nodes shows: stop one node's pings, the other alerts once after 35 min, and recovers once. Known gap: both down at once still alerts nobody (decision 0207).

## Phases
1. Two-node MVP (above): peers list with main host and VPS, plus the two-temp-dir test.
2. Quadlet spike (see Later), after phase 1 runs as normal services.
3. Quorum check, once 3+ nodes run.

## Later
- Quadlet spike: run the deadman parts as Podman Quadlet units ("containers later", decision 0207). Spike only after the MVP runs as normal services.
- Quorum check once 3+ nodes run: alert only when a majority agrees a node is down, so one node with a broken network does not raise false alarms.
- Single choke point analysis (seed): list every part all nodes share, where one failure silences the whole pod. First entries: the alert channels (web push service, GitHub); the peers list and the key copy step; the hub clock that drives the tick; a node whose own network is down, which sees every peer as down (quorum answers it). Each entry gets an owner and a fix or an accepted risk.
