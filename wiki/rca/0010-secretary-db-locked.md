# 0010: secretary calls died "database is locked"
<!-- Index: RCA 0010: secretary calls died "database is locked" -->

Found: 2026-12-11 CST, while working #188 (Claude looked
stuck on #186 for 20+ min with no status change).

## Symptom
Other secretary calls crashed with
`sqlite3.OperationalError: database is locked`. Example in
the user journal, 2026-12-11 11:16 CST: watch-gsu-runs ->
`tools/secretary` -> `migrate()` -> UPDATE -> locked.

## Cause chain (5 whys)
1. Why locked? `collect` held the SQLite write lock longer
   than the 5 s busy timeout other callers wait.
2. Why so long? Python's sqlite3 opens a write transaction
   at the first INSERT and keeps it until `commit()`.
   collect wrote rows, then made slow GitHub and board calls
   (seconds each) before committing.
3. Why no commit before them? The code was written as one
   batch per run; the network calls were added inside the
   loops later (board adopt, issue lookup, reactions).
4. Why did that matter now? More timers call the secretary
   (relay, gsu watch, hooks), so overlap became common.

## Why tests missed it
The fake gh answered instantly and no test checked the lock
from inside a fake call.

## Fix
`c.commit()` before every GitHub or board call in collect
and collect_reactions (tools/secretary). Tests L1, L2 in
tests/test_secretary.sh: the fake gh and fake board try
`BEGIN IMMEDIATE` with a 0.2 s timeout during each call.
Mutants: removing the commit before the board adopt, the
comments fetch, or the reactions fetch fails L1 or L2.
Not covered by a mutant: the commits before the per-comment
reactions fetch and before board calls for edits/reactions
(same pattern, kept as guards).

## Prevention
- Done: L1, L2 pin it.
- Done: lesson "never hold a DB write lock over a network
  call".
