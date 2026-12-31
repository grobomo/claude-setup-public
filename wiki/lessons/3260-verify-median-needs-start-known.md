# Lesson: a column median measured from createdAt is not a time in the column (#3260)
Topics: board-and-github testing

Source: #3260 (daily reflection of 2026-12-26: Verify median 162.1 h over 375 moves, every other column under 2 h).

`collect-issue-facts.py` measures a move from the card's previous move, and for a card's first move in the timeline from `createdAt`. A card created long ago and put straight into Verify (or whose earlier moves fall outside the `last:100` timeline events) therefore gets its whole age counted as time in Verify. That can inflate a median without any card being stuck.

What the change adds (a diagnostic only, no fix):
- `collect-issue-facts` prints `Verify exits: N, start unknown M` and `Median hours in Verify, start known only: H`. "Start unknown" is a Verify exit that is the card's first move in the window of timeline events we read.
- `board qa-stats` (read-only) prints `Verify now: N, due past N, no watch N` from the board copy and the QA watch rows, and `qa-close cap hits (1 day): N` from the secretary log. The reflection runner appends both to facts.md.

How to read it after 3 days of facts:
- Known-start median well under the all-moves median (target below 60 h): the metric was the problem; fix the collector (cap the first-move start, or read more timeline events).
- `due past` or `no watch` above 0 each day: qa-close is not closing; look at the cap lines and `board qa-backfill`.
- Both: fix both, in separate cards.

Not done here: no live data was read (worker tokens cannot read the board), so this lesson does not say which case holds.

Check: `sh modules/claude/daily-reflection/tests/test_collect_issue_facts.sh` and `python3 -I tests/test_board_qa_stats.py`.
