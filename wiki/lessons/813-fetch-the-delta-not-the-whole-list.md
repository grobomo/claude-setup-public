# Lesson: a cache that is only expired and refetched stays as slow as the whole list; fetch the delta (#813)

The cold board read fetched every project card (631 in 7 pages, 476 of them Verify cards that sit open for days), so archiving Done cards could not reach the target and the time grew with each new Verify card. The work depends on how many cards changed, not on how many exist.

What helps:
- Keep the last full copy and its times: `t` (last refresh) and `full` (last full fetch), and per card the project item's `updated` and the issue's `iu`.
- A cold read makes one cheap pass over all cards with only the small fields (item id, item updatedAt, issue number/state/updatedAt, Status, Agent; a draft's title), then fetches title, labels and Priority only for cards whose item or issue updatedAt differs from the copy, or that are new. A card that left the project or was archived is simply not in the pass.
- Do not use `issues(filterBy:{since})`: a Status move updates the project item, never the issue (checked live in the first review: issue 15:48, Status 16:13), so a delta by issue time misses every column move. The first version of #813 had this flaw; the fix is the item-time compare.
- The delta never resets `full`; the full refetch (BOARD_FULL_AGE, 24 h, or `--full`) stays the truth. Any failure of a delta query falls back to the full fetch: the fast path may only ever be an optimisation.
- `board list --time` is a dry run: it prints the time of the light pass, the heavy fetch of every card and today's full read, and saves nothing.

Check: `bash tests/test_board_delta.sh` (D2/D3: a card whose Status changed but whose issue did not is refreshed).
