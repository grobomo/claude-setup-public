# Lesson: a cache that is only expired and refetched stays as slow as the whole list; fetch the delta (#813)

The cold board read fetched every project card (631 in 7 pages, 476 of them Verify cards that sit open for days), so archiving Done cards could not reach the target and the time grew with each new Verify card. The work depends on how many cards changed, not on how many exist.

What helps:
- Keep the last full copy and its times: `t` (last refresh) and `full` (last full fetch). A cold read asks the repo for issues updated since `t` (minus a small slack) in one query, with each issue's project item (Status, Agent, archived flag) and merges them by number.
- A card that left the project or was archived shows no live item of the board in its issue, so the merge drops it. Anything the delta cannot see (a draft card, a project item removed with no issue update) is fixed by the full refetch once `full` is older than BOARD_FULL_AGE (24 h) or on `--full`. The delta never resets `full`.
- Any failure of the delta query falls back to the full fetch: the fast path may only ever be an optimisation.

Assumption to verify live: moving a card between columns bumps the issue's `updatedAt` (the timeline gets a status-changed event). If it does not on this repo, a card moved in the web UI shows its old column until the full refetch; shorten BOARD_FULL_AGE or read the project item times instead.

Check: `bash tests/test_board_delta.sh`.
