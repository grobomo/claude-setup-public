# Lesson: when a state flag is set now but its reason arrives later, a reader must not pair the new flag with the old reason (#1005)

`board block N "why"` adds the `blocked` label at once, but its "Blocked: why" comment goes through the secretary outbox (about 90 s later). The router's `unblock-cards` ran in between, read the PREVIOUS "Blocked:" comment, saw its blockers done, and lifted the new block (card 663, twice on 2026-12-17).

Fix: the router already leaves its own "Unblocked:" note when it uses a reason. A note newer than the newest "Blocked:" means that reason is spent; the label is a new block whose reason is still in flight, so do nothing (fail closed) until it posts. No extra calls: the comments were already read.

Pattern: two writes that look atomic to the writer (label + comment) are not atomic to a reader when one of them is queued. Mark consumed inputs (here: the Unblocked note) so a reader can tell "old" from "pending".

Check: `bash tests/test_unblock_cards.sh` cases U21-U25.
