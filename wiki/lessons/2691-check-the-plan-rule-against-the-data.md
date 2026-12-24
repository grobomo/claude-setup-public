# Lesson: before coding a plan's rule, check its test against the real data meaning; "has a ledger row" was not "the manager acted" (#2691)
Topics: comms-app testing

The plan said to skip drafts for items where `shadow.read_old` is not None. That value means the manager already acted, which is exactly the item the shadow must compare: the rule would have stopped every match row, and 9 existing tests broke at once. The real waste was a draft for an item whose "missing" row was already in the journal (key shadow-row-ID is taken, so the later row is a dropped repeat). The fix tracks posted row keys in a file next to the outbox. Gotcha: `replies_shadow.run` re-emits every row each tick and the hub dedupes, so "new rows" in a tick is not "new journal rows".
