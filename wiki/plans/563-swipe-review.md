# Plan: swipe review of gsu steps (#563)
<!-- Index: Swipe review of gsu steps || first part built, #563 -->

Status: built: (c) (#1085); (b) built (#1078); parts 1-4 and (a) built (#794).

User (#559, #563): in the app bell menu, one card per gsu step, one at a time; swipe to pick. Correction agreed on #563: swipe up approves the step and moves on, swipe down goes back.

## Boundary
The app only PICKS steps. It never runs one and `gsu` never reads it. Since (c) (#1085) `approval-queue plan` reads its answers only to LEAVE OUT a denied or questioned step (it names them on the gsu screen); an answer can never add a step. The sudo run still needs `gsu` and a typed "yes" in the terminal. A step in the app is display text read from wiki/queue/N.steps; the pinned, allowlisted copy that gsu runs is unchanged.

## Gestures (every one also has a 44 px button)
- Up: approve this step, next card.
- Down: back one card (answers kept, nothing sent).
- Left: deny, text box "Why did you deny?", posted on the card.
- Right: question, text box "What is your question?", posted on the card.
- Last card "Approve all steps in the gsu plan?": up approves the plan, only when EVERY step is approved (a denied or questioned step blocks it).

## Parts
1. `deck.js`: the shared swipe deck (`Deck.open`); #574 (Verify review) reuses it with other cards.
2. `gsu_review.py`: step ids (N:K:SHA8 of the command, so an edited step never inherits an old answer), answers, blockers, plan approval.
3. Server: GET /api/gsu-plan, POST /api/gsu-sum (fresh Haiku line per step, no tools, cached by step id, daily budget), /api/gsu-decide, /api/gsu-plan-ok. State: STATE_DIR/gsu-review.json (mode 600).
4. Bell menu: "Review gsu plan (N steps)" at the top of Updates.

## Built in the first PR / left for the next
Built: all of the above, tests GS1-GS14, browser steps.
Left (split): (a) DONE in #794: questions go to the receptionist chat (the card comment stays as the record) and an unread-reply badge on the chat button; (b) `approval-queue` reading the plan record (today the record is a state file plus one comment per card); (c) step-level filtering of the batch (the plan approval is all-or-nothing).

## Review
Plan agreed with the user on #563 (gestures). No separate subagent review was run (worker had none to hand); the manager reviews the PR. Checks: GS1-GS14 in modules/comms-app/tests/test_gsu_review.sh.

## Phases
Parts 1-4 and (a) are built (#794). Left, in order:
1. (b) built: #1078. `approval-queue steps [N ...]` prints the step ids from the same code as the deck. `approval-queue` reads the plan record, so the swipe deck and the queue show the same steps (today the record is a state file plus one comment per card). Test: a plan with 2 cards shows the same step ids in both.
2. (c) built: #1085. Step-level filtering of the batch: an approved step runs even when another step is denied; the plan approval stays all-or-nothing for the "approve all" card. Test: 1 denied of 3 steps leaves 2 runnable; a mutation that ignores the denial is caught.
