# 0092: A starved worker gets standing work, filed by the router (#953, part of #946)
<!-- Index: 0092: standing work for starved workers (#953) || proposed -->

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/file-standing-card:37); was proposed.

## Context
A worker in no-cards for STARVE_MIN minutes raises "starved" (#403). Only the manager reacts, so workers sit idle when the manager is slow (#946).

## Options
1. Wait for the manager (status quo). Fails: idle workers cost the most.
2. The router promotes manager-label cards. Fails: decision 0087 keeps those for the manager.
3. A list of recurring worker jobs; the router files one when a worker is starved and no worker-ok card is Queued.

## Choice
Option 3. `wiki/plans/standing-work.md` holds jobs (id, cadence, title, Plan). `tools/file-standing-card --apply` files the first due job as a Queued worker-ok card, at most one per run, and records the time in `standing-filed.json` in the state dir, so a job is not filed again within its cadence. Dry run is the default. The router step "standing" calls it (ROUTE_STANDING_CMD) only when a worker is starved, nothing worker-ok is Queued, and it is not a dry run.

## Why
Idle time becomes useful maintenance with no manager in the loop. The cadence keeps the board from filling with repeats; the one-card cap and the starved gate keep it small. It only creates worker-ok cards, so 0087 holds.

## Consequences
The list is plain markdown: add a job by adding a section. If a filed card sits unstarted, the worker is not no-cards, so no second card is filed.
