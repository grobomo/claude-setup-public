# Lesson: an idle worker under a P0 is a supply signal, so alarm on it, never hide it (#4453)
Topics: board-and-github

A "keep workers busy" fix (borrowing) hid that the P0 had no startable cards, because the only metric was busy %. Pair every "use idle capacity" rule with a metric of the goal itself (here P0-busy %) and an alarm on the gap. **Lesson:** measure what you want, not just activity.
