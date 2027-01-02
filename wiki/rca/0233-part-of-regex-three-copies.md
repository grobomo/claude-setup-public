# RCA: "(part of #N; text)" cards never got the parent's p0-of label (#4962)
<!-- Index: RCA: part-of regex in three copies || fixed in #4962, part of #1728 -->
Topics: workers

Found: 2027-01-01 14:42 CST, delegate dl-62a3315c (#4834).

## Symptom
13 Queued cards had "(part of #N;" or "(part of #N," in the title and no p0-of label; 11 had a P0 parent. The router holds a card without the label for the whole P0 (#4909 waited from 12:59). The manager copied the label by hand at 14:44.

## 5 whys
1. Why held? The router routes only p0-of-N cards during a P0.
2. Why no label? The add path, the filers and the sub-card scan all parse the title with `\(part of #(\d+)\)`, which needs ")" right after N. A title "(part of #N; text)" matched nothing.
3. Why three copies? Each feature (#655, #2310, #4892) copied the regex into its own file instead of importing one.
4. Why no test caught it? Every test title used the closed form "(part of #N)"; none had ";" or ",".
5. Why did nobody notice for hours? The lint (#2310) only prints and nobody acts on it, and the router has no step that fixes a gap.

## Fix (#4962)
- tools/part_of.py: the one parser; accepts ")", ";" and ",". The three files import it.
- `board heal-p0-labels`: adds the parent's p0-of-M to each open card the lint names, one log line per card. The router runs it every tick while a P0 is set.
- tests/test_part_of_parser_4962.sh: each title form, each copy, the heal; a mutation (old ")" only) fails it.

## Prevention
One parser means a new form is fixed once. The heal turns a silent hold into a fix within one tick.

## System that prevents it
Enforced by: tests/test_part_of_parser_4962.sh
Proof signal: open cards with a part-of parent that has p0-of-M but lack it after one router tick per week: 0
Check: bash tests/test_part_of_parser_4962.sh
