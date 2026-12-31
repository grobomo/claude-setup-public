# RCA: gsu success note repeated every hour on a card whose run had alread...
<!-- Index: RCA: gsu success note repeated every hour on a card whose run had alread... || #4512 -->

## Symptom
gsu success note repeated every hour on a card whose run had already passed

## Timeline
Seen on card 3512 (card text, not re-checked here): the note came back each hour. Not measured by me: the worker token cannot read the board.

## Cause chain (5 whys)
1. The same note posted on every queue pass. Why: the #652 path in queue_ask calls note() each time build_plan lists the card in `passed`.
2. Why listed each time: passed_before finds an old run with the same section, every pass, until retire_steps removes the steps file.
3. Why the file stays: retire opens a PR and waits for the merge, so for hours the card is still seen as passed.
4. Why no memory of the post: nothing stored which card and run pair already got the note.
5. Why a changed file is safe: passed_before needs the exact same section text (steps and pinned hashes) in the old plan, so a changed steps file gives no match, no note, and the card stays in Pending approval. This is covered by a test now.

## Why tests missed it
Tests ran queue_ask once per case, never twice over one passed run.

## Why nobody noticed sooner (missing alarm?)
A repeated note looks like normal activity; no sensor counts identical notes per card.

## Fix
`note_pass_once` in tools/approval-queue keeps `N RUNID` lines in STATE_DIR/approval-queue-noted and posts only for a new pair, at both note sites. Chosen over a time window, which repeats after the window.

## Prevention
tests/test_approval_queue_note_once.sh: two passes post one note; a changed steps file posts none; a mutant without the pair check fails.
