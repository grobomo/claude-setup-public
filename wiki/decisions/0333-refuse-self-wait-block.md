# Decision 0333: refuse a block on the card's own PR
<!-- Index: Decision: refuse self-wait block || write-time refusal plus unblock backstop (#4705) -->
Topics: board-and-github workers

Context: see RCA 0171. A card blocked on its own open PR can never be merged by the sweep.

Options: (a) refuse at write time only; (b) lift at read time only; (c) both.

Choice: (c). `board block N` exits 2 (nothing posted, no label) when a "PR M" ref is an open PR whose title starts with #N, or a "#M" ref is N. unblock-cards lifts old ones: all refs self -> "Unblocked: self-wait (...)"; mixed -> the self ref is ignored.

Why: the refusal stops new ones; the lift frees those already posted (and any written by other paths). Prior art: Symphony and GitLab refuse self-dependencies; bones-core detects cycles at read time (from the card plan, not re-checked here). A failed PR-list lookup allows the block (refusal) or skips self detection (lift): the normal checks then decide.
