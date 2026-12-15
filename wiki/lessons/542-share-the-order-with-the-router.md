# Lesson: when the screen order must drive the work, put it in one shared file and read it in both places (#542)

The card asked for drag-to-reorder "and work them top to bottom". Saving the order only in the app would have changed the picture but not the work: the router sorted by its own key (priority, pin, number). The fix is one small shared module (`tools/queue_order.py`) and one state file, read by both the app list and the router, so the two cannot disagree. Unlisted (new) cards rank after the listed ones, and an unreadable file falls back to the old order, so a broken file never stops work.

Also: the app list sort key was a tuple used by index in two places (`k[1]` for the red-dot sort). Adding a field in the middle shifted the index. Grep for every use of the tuple before inserting into it.

Check: `bash tests/test_queue_order.sh`, Q1-Q3 in `tests/test_route_cards_to_workers.sh`, QO1-QO9 in the app test; mutate `sort_key` or the router sort with `tools/run-mutation` and see a test fail.
