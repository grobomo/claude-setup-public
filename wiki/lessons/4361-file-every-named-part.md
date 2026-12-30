# Lesson: a part named in a spec is a card, or it will be lost (#4361)
Topics: workers wiki-and-docs

When a plan says "later cards" the promise lives only in prose, and nothing checks prose. In #3950 and #4162 part 1 merged and parts 2-4 never got cards until the user chased. File every named part as a card at spec time, blocked on the one before, so the board shows the whole job. Keep a count of named-but-unfiled parts so the failure is visible.

Check: grep wiki/plans for "later card" and "Next cards", and compare with the "## Phases" list.
