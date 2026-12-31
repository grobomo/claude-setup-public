# Lesson: when work collides with an open PR, file it with an After line instead of dropping it (#4444)
Topics: board-and-github testing

A split item whose files overlap an open PR used to be skipped, so the request went back to the step supply and could be lost. tools/unblock-cards already blocks a Queued card until every "After: PR M" line has ended, so the router now files the card with those lines: the board shows the waiting work, and the existing unblock machinery starts it.

Gotcha: tests that share a rolling hourly card cap break when a change files more cards earlier in the same test; pin the cap (ROUTE_CARD_CAP) in the check that depends on it.
