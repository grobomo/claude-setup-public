# Lesson: a log of states cannot be replayed into causes (#935)

#913 asked why workers idle 37 % of the time. The history only
stores the state per beat, not the inputs (which cards were
queued, why each was skipped), and the board of that time is
gone. A cause report was impossible after the fact.

Check: before asking "why" of a log, see whether the log
holds the inputs of the decision. If not, first add them.
