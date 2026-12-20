# 0014: Now column still drifted from the status line
<!-- Index: RCA 0014: Now column still drifted from the status line || (#219) -->

Found: 2026-12-11, by the user (#219 "Items in
now status do not match status line"; #166 is
the same report). Second time: see
[0007](0007-status-line-now-card-drift.md).

## Symptom
The status line named three issues; the app's
Now group held two of them, or an old card.

## Cause chain (5 whys)
1. Why a mismatch? The Now column had four
   writers: tools/doing (focus), the secretary
   (focus on hand-off and resume), `board move N
   Now` by hand, and `board news` (an answered
   Waiting card went to Now).
2. Why did they disagree? Each wrote only its own
   card. None knew the others' cards, so a moved
   card stayed in Now after its task line ended,
   and claude2's task line (another user's state
   dir) never reached the board at all.
3. Why did 0007's fix not hold? It tied ONE writer
   (tools/doing) to the board. It made the writers
   agree more often; it did not remove the other
   writers.
4. Why not caught? Tests checked each writer on
   its own; none compared the board with all task
   lines, or covered a second Claude.

## Fix
- One rule: `record-claude-status.py --now` = the
  leading `#N` of every fresh task line, all
  status dirs (CLAUDE_STATUS_DIRS).
- `board sync-now` makes Now equal that set
  (listed -> Now with its Agent, others out).
  tools/doing and the secretary call it.
- `board move N Now` is refused; `news` moves an
  answered card to Queued.
- The app applies the same rule when it draws the
  list, so the page is right even if a board
  write failed; the wake timer runs sync-now
  every 15 min as a backstop.

## Prevention
- Tests: test_board 34g-34l, record-claude-status
  --now, secretary 6a/7b, comms-app NO1-NO4, wake
  2d. Mutants killed: 14 (refusal, agent, news,
  fail check, config key, fresh, dirs, resume
  sync, order, app x4, wake).
- Lesson: one source of truth, computed by one
  shared rule that every writer and reader calls.

## Update 2026-12-18 (#1422)
The "one rule, many writers" fix drifted again (about 7 stores by December). Decision [0124](../decisions/0124-assignment-has-one-writer.md) removes writers instead: `routes.db` is the only source for worker -> card. Plan: [assignment-one-source](../plans/assignment-one-source.md).
