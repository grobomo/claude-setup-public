# Lesson: a text normaliser that joins lines breaks any later check anchored at a line start, so split off such sections before flattening (#2225)
Topics: testing
`board block` joined the whole reason onto one line, so the claim gate (#1607) never saw "Evidence:" at a line start and refused it. Fix: split at the first `Evidence:`/`Sources:` line, flatten only the part before it, and let readers (unblock-cards) use the same split, so proof refs never count as blockers.
