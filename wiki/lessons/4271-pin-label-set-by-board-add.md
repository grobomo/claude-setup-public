# Lesson: the assign-of-N label is put on a card by tools/board add, not by assign-worker, so the topic check lives there (#4271)
Topics: board-and-github testing

<!-- Index: Lesson 4271: pin label topic check lives in board add || assign-worker only makes the label -->
assign-worker makes the `assign-of-N` label; `tools/board add --label` puts it on a card. A guard against off-topic pinned cards must sit where the label is applied. Test it with a stub gh and `tools/run-mutation` (it mutates a copy, so do not pass the mutant path to the test).
