# Lesson: a file's mtime says "last written", not "last fully refreshed"

The wake script refreshed the board snapshot only when the file was older than 15 minutes. But `tools/board snapshot_set` rewrites that file on every card move. On a busy board the file was never 15 minutes old, so the full list never ran. A card whose `{worker-ok}` tag got lost stayed untagged for hours, and the Stop hook kept telling the manager to take a worker card (#363).

Fix: a separate stamp file (`board-snapshot.full`), touched only after a full list. Freshness is the stamp's age. Test 2e touches the snapshot (like a move) with an old stamp and expects a full list.

Check: when a cache uses mtime for "is it stale?", list every writer of that file. If anything does partial updates, mtime is the wrong clock; use a stamp written only by the full refresh.
