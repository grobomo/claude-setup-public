# Lesson: a check that excuses a card on one side must excuse it on the other (#763)
Topics: testing board-and-github

The status-now check allowed an open PR for "in Now, no task line" but not for "task line, card Queued", so a fix run on a card with an open PR kept alarming. Lesson: when a rule excuses a state, list every check that state can trip. Also parse PR titles that list several cards ("#1, #2 x").
