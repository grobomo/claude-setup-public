# RCA: A direct user chat had no manager card, so the user had to ask for one
<!-- Index: RCA: A direct user chat had no manager card, so the user had to ask for one || #4589 -->

## Symptom
A direct user chat had no manager card, so the user had to ask for one

## Timeline
- 2026-12-30 12:42-12:43 CST: the user asked for a tracking card for a direct chat; one was made only after the ask.
- Not measured here: the 7-day count of direct chats with no card and the delay to a card. Workers cannot read the server chat log (STATE_DIR/direct-chat.log). Owner: the main Claude (manager) reads that log on the server and adds the two numbers to this page; the hook log gives them from now on.

## Cause chain (5 whys)
1. The chat had no card. Why? Nothing made one.
2. post-direct-chat.py (#4000) posts only on the card the task line names, else on "Secretary queue".
3. Why only that? #4000 was built to record chats, not to track the work they start.
4. Why was the gap not seen? A chat that starts new work looked like any comment on an old card.
5. Why did the system allow it? No rule or hook said "each direct chat has its own manager card".


## Why tests missed it
The #4000 tests check that a chat is posted, not that a card exists for it.

## Why nobody noticed sooner (missing alarm?)
Only the user saw it. The hook's log line now says when a chat has no card (board down or refused).

## Fix
New UserPromptSubmit hook modules/claude/continuous-work/open-direct-chat-card.py (#4589): a new topic opens a manager card (board add Now --manager) and sets the task line; a follow-up within 30 min of a chat on the task-line card opens none; the same text twice opens one; a correction (dl-30a9b459) always opens its own card.

## Prevention
Test tests/test_open_direct_chat_card.sh; a mutation of the 30-min window fails it (dl-5f65e124). Known limit: hooks of one event run in parallel, so post-direct-chat.py may still post the first chat on the old card; fixing that is another card.
