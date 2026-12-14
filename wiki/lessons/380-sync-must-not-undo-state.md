# Lesson: a sync must not undo a later state change (#380)

- A "make X match the task lines" sync can fight another writer: queue-check moved #338 to Verify, then sync-now saw a stale task line and pulled it back to Now.
- Rule: a sync only moves cards along the path it owns (Queued -> Now). Skip states another writer set on purpose (Verify, Done).
- Test: put the card in the other state, run the sync, assert it stayed. Mutate the guard to see the test fail.
