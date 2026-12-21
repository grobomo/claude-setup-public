# Lesson: a "changed since T0" filter must key on updated_at, never created_at (#1803)
Topics: testing board-and-github

A catch-up pass after the board import reads cards changed after the import start T0. A label edit on an old card leaves created_at old and moves only updated_at, so a filter on created_at silently drops the edit: the hub keeps the old label and nobody notices. The scenario import-mid-create seeds exactly that (one card made after T0, one card's label edited after T0); the created_at mutation leaves "MISMATCH #202 labels" after the catch-up and the scenario fails. GitHub's own `since` query on the issues listing also means "updated at or after" (REST docs, "List repository issues").

Second point: when an API has no update route (the hub tasks), record changes as append-only entries (a journal entry `board.update`, newest wins) instead of creating a second task per change; the import stays idempotent.

Check: `tools/run-mutation modules/ingest/follow.py 'ts(c["updated_at"]) > t0' 'ts(c["created_at"]) > t0' -- tests/harness/run-scenario import-mid-create` prints CAUGHT.
