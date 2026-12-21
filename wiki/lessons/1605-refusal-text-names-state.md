# Lesson: a refusal message must carry the values it compared, or the next one stays a mystery (#1605)
Topics: workers general

#1590 logged "main moved" for PR 1069 while main equalled the base, and nothing in the log said why. One path that gives exactly that: an earlier batch PR is skipped (closed meanwhile), main stays at base, and the next PR's tree check fails. `hand-merge-pr --batch` now prints main's sha and tree and the wanted ones. Rule: when a guard refuses, print both sides of the comparison.
