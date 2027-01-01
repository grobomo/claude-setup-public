# 0254: A worker idle in p0-standby may borrow a normal card (#3655)
<!-- Index: 0254 P0 standby borrow || accepted, part of #1728 -->
Topics: board-and-github

Amends: 0188

Superseded by 0314 (#4453): P0 borrowing is off; this record is history.

Status: accepted 2026-12-27.

## Context
Under a pending P0 the router starts only P0 cards (p0-of-N). The master plan (wiki/plans/rebuild-master-plan.md, Phase section) says: "The freeze holds only cards that touch a part being rebuilt or retired; all other cards keep running." The user's R21 reads: "I started a new P0 for this card but all workers were working on other cards. Once you have the plan finalized assign workers to help you build each component". So P0 must come first, but a worker with no P0 card to start should not sit idle for hours while the P0 waits on merges.

## Options
1. Keep p0-standby strictly idle (status quo): safe for P0, wastes workers.
2. Let any idle worker start normal cards at once: P0 cards that turn startable find no free worker.
3. Borrow after a wait: a worker idle in p0-standby for P0_BORROW_AFTER_MIN (default 15) minutes, with no startable P0 card for it, may start one normal Queued card.

## Choice
Option 3, in tools/route-cards-to-workers (may(), borrow_ok(), p0_pass()).
- When: the worker's first-seen time in STATE/p0-standby-seen.json is at least P0_BORROW_AFTER_MIN minutes old, and no p0-of-N card in the pool is startable for it. A startable P0 card always wins. ROUTE_P0_BORROW=off turns the borrow off.
- A pinned worker keeps its pin rule (only its pinned card); another worker's pinned card is never borrowed.
- How it ends: the borrowed run is recorded in STATE/p0-borrow.json (worker: card). p0_pass does not stop it when a P0 card turns startable; a free standby worker gets the P0 card. The run ends on its own (PR or flag). Then the worker is back in p0-standby with a fresh clock, so a second borrow needs another full wait. The record is dropped once the run is gone.

## Why
The wait keeps P0 first: a worker that could soon get a P0 card is not taken away at once, and a borrow never preempts or is preempted. Cost: one normal card may run during P0.

## Undo
ROUTE_P0_BORROW=off, or revert the PR.
