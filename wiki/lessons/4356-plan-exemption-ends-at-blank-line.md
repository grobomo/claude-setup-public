# Lesson: an exemption that ends at a blank line exempts nothing when the writer puts a blank line right after the heading (#4356)
Topics: testing workers

The claim gate's `Plan:` exemption stopped at the first blank line; the planner writes `Plan:`, a blank line, then the items, so every plan line was checked as a claim (wiki/rca/0100-planner-plan-text-checked-as-claims.md).

- Test a text exemption with a real post from each writer it is meant for, not a hand-made one-paragraph sample.
- Prefer keying an exemption on who posts (the poster name) plus line labels over guessing block ends from blank lines.
