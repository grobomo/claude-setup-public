# Lesson: dedupe a recurring card by a metric key against the open board, not today's file (#3001)
Topics: board-and-github workers
<!-- Index: Lesson: one open scorecard card per metric (#3001) -->

The twin check read only that day's cards.txt, so the same over-limit metric (the title differs only in its numbers) got a new card every day: 6 open cards shared one title.

Rule: key = title text before its first digit; if an open board card has the key, post on the newest one (with an Evidence part, #2089) and add nothing.

Check: `python3 -I modules/claude/daily-reflection/tests/test_scorecard_one_per_metric.py`.
