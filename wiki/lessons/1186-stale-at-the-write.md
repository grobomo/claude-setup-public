# Lesson: mark a cache stale at the write call, not at the command start (#1186)

Marking "stale" before every command that might write made the copy stale on runs that wrote nothing (verify/agent/answered, ~600 runs/h). Put the invalidation in the one write helper (gh(), after the call, also on timeout). Also skip no-op writes (card already in the column). Gotcha: a card with no Status reads as Queued, so a Queued move must still write.
