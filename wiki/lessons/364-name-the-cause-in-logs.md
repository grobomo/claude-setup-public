# Lesson: a log that records only "how many" cannot tell you "why"; keep the reason and group by it (#364)

The Stop-hook log (`stop-loops.txt`) kept `block` lines, but the daily reflection dropped the text after `block`, so a burst of blocks showed a count and no cause. The hook already wrote the reason (`block: <rule> (detail)`); the report threw it away.

Fix: capture the rest of the line, reduce it to a rule name (cut at the first "(" or digit so changing counts collapse into one reason), and print a count per reason under each burst.

Check: when a report shows a number without a cause, look at the raw log first. The data is often there and only the parser lost it. Normalise variable parts (counts, item text) before grouping, or every line becomes its own group.
