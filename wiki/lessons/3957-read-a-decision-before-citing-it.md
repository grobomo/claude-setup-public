# Lesson: read a decision's title before citing it, not its number from memory (#3957)
<!-- Index: Lesson 3957: read a decision before citing it || 0124 was cited for tier S -->
Topics: wiki-and-docs

RCA 0037, plan 3957 and decision 0282 cited "decision 0124" for "tier S stays with the manager". Decision 0124 is "assignment has one writer: routes.db", about which worker owns which card. The tier S rule is in decisions 0133 (protected-path tiers) and 0136 (tier S is the only manager gate left). The wrong number was caught only because an auto-recall note printed 0124's title after an unrelated command, before the PR merged.

Rule: when a page says "decision NNNN", open that record (`sed -n 1,5p wiki/decisions/NNNN-*.md`) in the same turn, and check that its title or Choice says what you claim. For a rule, `grep -l 'TERM' wiki/decisions/*.md` finds the record that owns it.

Check: before pushing a wiki page, list its decision numbers (`grep -o 'decision[s]* [0-9, and]*' FILE`) and read the title line of each one.
