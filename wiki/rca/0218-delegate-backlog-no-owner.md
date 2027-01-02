# RCA: the delegate backlog the filer skips has no owner (#4880)
<!-- Index: RCA: delegate drafts and keys over 24 h nobody folds or files || fixed in #4880, part of #4834 -->

Found: planner draft dl-f9239711. Card text (ledger read with board titles): 145 draft keys "pending planner: not a full spec", no card, median age 2502 min, max 8350 min; the facts line said "148 older than 24 h (planner: fold or file)". Four drafts were refiled by hand after watchdog "owner has no card" alerts.

## Symptom
The backlog only grew. Lane throughput of the last 24 h: not measured here. The worker clone has no live delegate.jsonl, and the numbers above are the planner's read, quoted from the card. The drain run writes one count per run (delegate-backlog.jsonl), so the next RCA has a series.

## 5 whys
1. Why did 145 drafts sit with no card? The filer skips drafts (not a full spec) and keys over 24 h by design (decision 0343).
2. Why did the design leave them? 0343 handed them to "the planner: fold or file" and counted them in the facts line.
3. Why did the planner not do it? Its lane failed or was busy with user work (PR 4324, #4865, fixes only the user lane), and no job was bounded to take a few per run.
4. Why did nobody notice? The facts line is a hint: it names a role, not an actor, and shows a count with no trend.
5. Why was the hint accepted? 0343 measured the flood risk (stale cards) and gave no owner for the remainder; a count without a trend or a job is not an alarm.

## Options
A: let the planner LLM fold each one (needs a reliable lane; that is what failed). B: a deterministic bounded clock job (chosen, decision 0345). C: bulk dead-letter everything over 24 h (loses live work).

## Fix
tools/drain-delegate-backlog, run every 5 min, takes the 5 oldest backlog keys: dead when a board card titled with the key is closed, when every card the text cites is closed, when a newer live key has the same title, or when the text is under 30 chars; carded when an open card has the key; else a new full-spec delegate ("Plan: TITLE supersedes KEY ...", old text quoted) that the filer turns into a card. The facts line shows "backlog N" and "BACKLOG GROWING a -> b" when it rose.
Limits: a PR merged with no closed card is not detected (cards-json has no PR data). A promoted spec is the old text quoted, not a rewrite, so the worker who takes the card may find it thin; a spec that the board refuses goes dead with a re-queue command in the facts line (no second try by the drain).

## System that prevents it
Enforced by: tests/test_drain_delegate_backlog.sh (fixture: closed card, same-title twin, live draft: 2 dead rows, 1 full spec; facts alarm on growth)
Proof signal: backlog count in the SESSION FACTS line drops on 2 runs in a row; growth runs per day: 0
Check: bash tests/test_drain_delegate_backlog.sh
