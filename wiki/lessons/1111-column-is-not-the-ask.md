# Lesson: a board column that means "waiting for an answer" needs a rule that moves cards out when the ask closes, or it goes stale (#1111)

- Seen: #831 sat 11 h in "Waiting on user" after its ask was closed by a comment without a marker; only a user comment moved cards out.
- Fix: the hourly sweep recomputes the app's own ask rule over all comments and moves the card when no ask is open on 2 runs 15 min apart.
- Rule: when a state is derived (open ask), do not store a copy (the column) without a job that re-derives it. Read the full history, not a recent window.
