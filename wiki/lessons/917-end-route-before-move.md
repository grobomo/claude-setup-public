# Lesson: 917: end the worker's route before moving its card

When two writers own one column, order the writes so a reader in between sees a consistent state. The router moved a card to Queued while the worker's task line was still fresh (15 min rule), so any other worker's `tools/doing` (sync-now) pulled the card back to Now; the release then pushed it to Queued again. Release first, then move.

**Lesson:** a "derived" state (Now = fresh task lines) must be switched off before the stored state is changed, or the derivation undoes the change.
