# Plan: worker flow redesign (#1420, P0)
<!-- Index: Worker flow redesign (#1420) || P0: fast router, remote end signal, batch merge, flow alarms -->

Status: reviewed 2026-12-18 (fresh subagent: 5 must-fix, 5 should, all folded in; design changed to "make the router fast" before any new unit); building.

## Problem

The user (#1420): idle workers cut 5 workers to about 1.4. "Fix root cause. Redesign the whole system from scratch if you need to but plan and test appropriately. Build for long term maintainability and intuitive operation."

Measured (`tools/measure-worker-busy`): busy share over 8 h, claude2 49%, claude3 48%, claude4 30%, claude5 9%, claude6 7%. Over 3 h at 18:47 CST: 44 / 25 / 21 / 11 / 8 %.

About 30 earlier idle-worker cards (#275 ... #1395) each fixed one symptom. None set a target for the whole flow, so the slowest stage stayed hidden.

## Model

Work moves through four stages. Output is capped by the slowest one:

```
supply -> dispatch -> work -> merge
(specs)  (router)   (hosts)  (CI)
```

1. **Supply**: startable Queued cards (worker-ok, not blocked, no open PR, no file overlap). Under-supply: c5 idle 85 min and c6 idle 123 min in 3 h with only blocked, manager or taken cards.
2. **Dispatch**: the time from a free worker to its next card. The router runs inside claude-wake.service (`wake-idle-claude.sh:196-200`). The timer fires every 2 min, but one run takes 7-10 min (#1350): dispatch 600 s, router 960 s, reap, retarget, merge sweep and queue check run one after another (`:190-230`). The router itself blocks up to 900 s on each inline PR review (`tools/route-cards-to-workers:2484`), and its flock makes a second pass exit quietly. Remote workers (claude5, claude6, the idlest) are seen only by the router's ssh poll; #1464 does not cover them (`tools/route-if-run-ended:18-19`, PR 1186).
3. **Work**: host capacity. The local host has 2 CPUs for 3 workers; the router holds runs above `ROUTE_MAX_LOAD` (worker-busy-watch.md).
4. **Merge**: approved PRs merge one at a time, each after a fresh CI run on the newest main. 45-68 approved PRs waited, the oldest 19 h. A card whose PR waits cannot be reopened or built on, so supply dries up too.

## Targets (each one measured, each one alarmed)

- Fleet: busy share >= 80% per worker over 3 h. Alarm LOW-BUSY (PR 1142, live).
- Supply: startable cards >= free workers + 2. Alarm LOW-SUPPLY (new).
- Dispatch: free worker -> new card, p95 <= 2 min. Alarm SLOW-DISPATCH (new).
- Merge: approved -> merged, p95 <= 60 min. Alarm MERGE BACKLOG (exists; threshold to 60 min).

One "flow" line in session facts shows all four (#1484 extends to this).

## Design

Make the existing router fast first; build a new unit only if the measurement after that still misses the target (the review's simpler alternative: no change to protected units).

1. **No blocking work in the router.** PR reviews run in the background, like the exam does today; the router records "review started" and goes on. The router's own run then fits in seconds, so the 1-min `claude-route-now.timer` from #1464 (PR 1186) can actually start a card each minute (the routes.db.lock flock is reused, not replaced).
2. **Remote end signal.** A cheap check for claude5/claude6 (one ssh call per VPS per minute reading the run-end marker, a 10 s ssh timeout, skip a down host for 5 min) so a VPS worker gets its next card as fast as a local one.
3. **Merge by batch.** #1468 first (the sweep stops spending its budget re-touching approved PRs), then batch merge phase 3 (#1467) with a rollback flag (`merge-batch/STOP` exists). The hand-run serial loop is retired once phase 3 is live.
4. **Supply as a measured stock.** The router writes the startable count into the heartbeat's existing "starved" key (`wake-idle-claude.sh:80`). LOW-SUPPLY fires when startable < free workers + 2 for 10 min, naming the top cause codes (A-K). The manager writes specs first on LOW-SUPPLY.
5. **Alarms match the targets.** LOW-BUSY at 80% (today 50%, show-only, `tools/worker-alarm:27`), SLOW-DISPATCH, LOW-SUPPLY, MERGE BACKLOG at 60 min; one flow line in session facts (#1484).
6. **Capacity.** No new workers until busy share holds 80%.

Other idle causes counted, not redesigned here: P0 standby itself (cause G: a P0 with fewer parts than workers idles the rest, so this P0 gets at least 5 parts), usage limits, cards that wait on their own PR (cause H counts review rows), session start cost, an unreachable VPS (60 s ssh timeout per call, `route-cards-to-workers:251`).

## Phases

0. Baseline (manager, now): busy share (done, on #1420), and gh and ssh calls per hour from the gh shim log (`wake-idle-claude.sh:44`), before any change.
1. Step timing (#1350, worker; wake `step()` is merged, router timing is PR 1145): merge PR 1145, post per-step numbers. Test: one log line per step, numbers on the card.
2. Early reap (#1464, PR 1186, in review): next local card within 1 min of a run end. Test: fake run end -> a route call within 60 s; plus a test where a wake router already holds the lock.
3. Router reviews in the background (new card, worker): the review leaves the router's run; the router returns in under 30 s with a review pending. Test: a fake review command sleeping 600 s -> the router exits in < 30 s, and the verdict is picked up next tick.
4. Remote end signal (new card, worker): claude5/claude6 run end -> next card within 2 min. Test: a fake ssh with a marker -> a route; a down host -> skipped 5 min, no 60 s stall.
5. Merge throughput: #1468 then #1467 (worker). Test: as in batch-merge-train.md; the live metric approved -> merged p95 <= 60 min over 24 h.
6. Flow alarms (new card, worker, with #1484): LOW-BUSY at 80%, LOW-SUPPLY, SLOW-DISPATCH, MERGE BACKLOG 60 min, startable count in the heartbeat. Test: fixture logs for each alarm, fire and no-fire.
7. Verify (manager): 24 h `measure-worker-busy --hours 24 --causes` after phases 1-6 merge; compare the gh/ssh call counts with phase 0; post on #1420. Done when all four targets hold for 24 h. If dispatch still misses 2 min: plan the router as its own unit (moving the history append and the sweep order too).

## Risks

- Two routers at once: the existing routes.db.lock flock; phase 2 tests a held lock.
- A 1-min router costs API calls: count gh calls per hour before and after (phase 0, phase 7).
- Batch merges land untested intermediate trees: accepted in batch-merge-train.md (end state tested, each squash revertable).
- A 1-min router adds ssh to the VPS every minute: phase 0 counts calls; phase 4 caps them (one call per VPS per minute, skip down hosts).
- Background reviews race the next tick: the reviews table row is written first (as today); a test covers a verdict landing mid-tick.
- Rollback: each phase is one PR, reverted alone; batch mode stops with `merge-batch/STOP`.

## Sources

- #1420 comments (user, 2026-12-18); measure-worker-busy output posted there.
- `systemctl --user cat claude-wake.timer`: OnUnitActiveSec=2min (checked 2026-12-18 18:52 CST).
- [batch-merge-train.md](batch-merge-train.md), [worker-busy-watch.md](worker-busy-watch.md), decision 0114.
