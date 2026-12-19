# Lesson: a stop self-check must know the card it flags may be the work in progress (#1580)
Topics: workers general

The Stop hook told the manager to "start card #1420" while the manager was running that P0 (reviewing P0 PRs, writing sub-cards). The check only looked at the board column, not at what the reply said. Now, with STATE/P0 set and open {p0-of-N} cards, a reply that names #N, a sub-card, "p0-of-N" or a "P0 PR" counts as in progress. A reply naming none still blocks, and so does a P0 with no sub-card yet. Match card numbers with a word boundary (#41 must not match #410).

Check: bash modules/claude/continuous-work/tests/test_work_hooks.sh (cases 5p6 to 5p10).
