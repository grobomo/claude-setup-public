# Lesson: a new cap should reuse the existing "is it open" test (#1534)
Topics: wiki-and-docs

Counting open asks with the same `asked()` function that `say` already uses keeps the cap and the refusal rules from drifting apart. Exempt repeats of an already-open ask, or the cap would block the agent from re-stating a question it may legitimately repeat.
