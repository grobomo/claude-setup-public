# Plan: refill the worker queue automatically (#976)
<!-- Index: Refill the worker queue automatically (#976) || standing gate fix, backlog, alarm, planner agent, idle metric -->

Status: planned 2026-12-17.

User (#976): "You should not be the single point of failure ... You should not be manually refilling the queue unless it's an emergency. Build automation that does everything for you. I never want to see an idle worker due to an empty queue again."

## Root cause (2026-12-17 01:20 CST)

The standing-work filer (#953) exists but never fired: no `standing-filed.json`, no "standing work:" log line. The router calls it only when `queued_ok_cards(cards)` is empty. That list counts every Queued worker-ok card, including ones no worker may take. At the time it held 828 and 843 (label `blocked`) and 867 (a parent with open sub-cards). Three workers sat "no-cards" with why `C: [828, 843]`, `D: [867]`, yet the gate saw three cards and stayed shut.

**Lesson:** a gate must count the same thing the worker sees. "Cards exist" and "cards a worker can take" are different lists.

## Goal and test

0 empty-queue idle minutes: a worker never waits for a refill (#1272; was "no worker idle more than 10 minutes"). Measured as "empty-queue idle minutes per day"; target 0.

## Phases (each one worker-ok card, built in this order)

Review (fresh subagent, 2026-12-17) changed the order: the backlog and the alarm come before "fill to idle", because the 5 standing jobs (7d/14d cadence) run dry within a week.

1. **Gate on the starved verdict** (built: #994, PR 755). In `tools/route-cards-to-workers` (standing step, `if assigned:` block) drop the `not queued_ok_cards(cards)` test. A starved worker already means no card was routable to it (why-codes B-H all count). Gate: `star and not dry and not p0`. Log one "standing: filed #N" or "standing: skip (reason)" line every time a worker is starved. Dedup: skip a job whose card from the last filing is still open. Tests in `tests/test_route_cards_to_workers.sh` (near ST1): the 2026-12-17 board (828/843 blocked, 867 parent, 3 starved) files a card; a card held for E (hint) or F (file overlap) with a starved worker files one; P0 on files none; an open standing card of the same job files none.
2. **Backlog that never runs dry** (built: #995, PRs 753 and 756). `wiki/plans/backlog.md`: one-time worker jobs in the standing-work format, no cadence. `tools/file-standing-card` takes the top backlog entry when no standing job is due and records `backlog:<id>` in the state file (#1003; the tracked file stays clean). Review follow-ups (#949) and role agents add entries. Tests in `tests/test_file_standing_card.sh`: nothing due + 2 entries -> the top one is filed and marked; all filed -> "nothing due".
3. **Emergency alarm** (built: #997, `refill_alarm` in the router; marker STATE/refill-alarm; ALARM_MIN=30). A worker starved 30 minutes while the filer filed nothing (or failed: `board add` error in `errors`) -> one manager card "Queue refill failed: WHY", deduped while open. Not raised when the router skipped assign (stop-all, limits high, board fetch failed). That card is the only time the manager refills by hand. Tests: starved 31 min + "nothing due" -> one card; next run -> none; stop-all -> none.
4. **Fill to the idle count** (built: #998). Up to one card per starved worker per run (standing first, then backlog). Test: 3 starved, 1 standing due, 5 backlog -> 3 cards.
5. **Planner role agent** (built: #999, `modules/claude/role-agents/refill-backlog-from-plans.py`, a script, not an LLM; needs #978 phase 6 installed). Runs when the backlog has fewer open entries than 2x the worker count. Reads plans in `wiki/plans/` whose first `Status:` line starts "planned" or "building", and whose phases are a numbered list under a `## Phases` heading. A phase counts as built when the plan names a merged PR or closed card for it. It writes the first unbuilt phase as a backlog entry starting "Plan:" and naming its source plan. Uses the runner's caps and cooldown. Tests: a fixture plan with phase 2 unbuilt -> one entry for phase 2; Status "done" -> none; an entry already in the backlog -> none.
6. **Metric** (built: #996, `tools/report-idle-minutes` and a scorecard line). The daily report shows empty-queue idle minutes per worker. Definition: for each pair of back-to-back router-history entries, if the worker was "no-cards" in the first, add the gap (capped at 10 min). Test: entries at 0, 5 and 10 min with "no-cards" at 0 and 5 -> 10 min; a gap of 60 min counts 10.
7. **Keep a buffer** (built: #1272). Seen 2026-12-17: all 5 workers no-cards for 5-8 minutes, because the filer waited for the starved verdict. After assign the router counts routable cards (`Router.routable`: the assign pool, same skips: Queued, open, worker-ok, not blocked, not routed, not a parent of open sub-cards). Target = worker count (local + remote). Short by N -> the standing step files up to N cards now (journal "buffer: routable R < target T, filing N"); the starved path still drives the alarm. Not starved: the planner runs without `--starved`, so its cooldown holds. Tests BF1-BF6 in `tests/lib/route-parts/part3.sh`.

## Card order

Standing and backlog cards are filed at **P4**, so cards from the user (P3 by default) and higher go first (router sort: `(prio, not pin, number)`).

## Out of scope

- Security: these cards are written from repo files and role-agent output only, never from outside text.

## Review

Fresh-subagent review done 2026-12-17: root cause confirmed and widened (E/F/G cards also shut the gate), phases reordered, P4 for card order, test files named.
