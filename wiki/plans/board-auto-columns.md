# Plan: board columns move by themselves (#87)
<!-- Index: Board columns move by themselves (#87) || Now = the item being worked on -->

Status: done 2026-12-09 (steps 1-3 built; tests 44+45 pass, break-tested). Card #87.

## Ask (user, #87 comment, 2026-12-09)
"I saw like 5 issues in now category but I don't think you are
multitasking them all at once. Would like to see the inactive ones in
the "next" group and have hooks that move cards automatically so you
don't have to think about it".

## Design
"Now" = the issue of the item the secretary is handing me right now.
The moves happen inside tools I already run, so no new hook or timer:

| When | Move |
|---|---|
| `secretary next` gives an item for #N | #N -> Now; every other Now card -> Next |
| `secretary done` reply has a question (ask marker) | #N -> Waiting on user |
| user comments on #N (`board answered`) | #N -> Next (queued; was Now, #76) |

Done is still my explicit call (`board move N Done`) after checking.
New command: `board focus N` (the first row). Reverses the #76 rule
"answered -> Now": a user comment now queues the card in Next until
the secretary hands it over, so Now never holds more than one card.

## Steps (tests first)
1. tests/test_board.sh: focus, answered -> Next. Break tests.
2. tests/test_secretary.sh: next calls focus; done with ask marker
   moves to Waiting on user; done without one does not.
3. Build, run all, clean up the live board once, reply on #87.
