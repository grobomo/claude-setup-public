# Lesson: an empty list from a good read is a fact; give it its own exit code (#1837)
Topics: workers board-and-github

PR 1483 had its whole change on main through another PR, so its files list was empty. The merge gate mapped "no files" to exit 2 ("cannot decide, next tick"), the same code as a failed read, so the sweep retried it every tick and the batch builder kept batching it. A good read of an empty list means "nothing to merge", which is a decision; a failed or garbled read stays exit 2 (#1605). Reading the list through `read_json` also turns a garbled reply into exit 2 instead of a traceback.

Check: `bash tests/test_self_merge_pr.sh` (empty list = exit 5, garbled = exit 2) and `bash tests/test_route_merge_green_prs.sh` (closed once, card verified).
