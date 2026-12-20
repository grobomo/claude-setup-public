# 0011: `done --react` was posted as reply text
<!-- Index: RCA 0011: `done --react` was posted as reply text -->

Found: 2026-12-11 22:48 CST, by the user on #107 ("Your
text wrote --react +1 but I'm guessing that was supposed
to be a reaction").

## Symptom
Six replies on 2026-12-11, 22:45-22:52 CST, ended with the
literal text ` --react +1` (one with ` --react`). The
intended +1 reactions on the user's comments never
happened. Evidence: outbox rows 741-745 and 747 in
secretary.db.

## Cause chain (5 whys)
1. Why posted? `done ID ...` joined every word after ID into
   the reply; it knew no flags except `-F`.
2. Why was `--react` passed? Claude assumed `done` could
   react in the same call, a guess from memory. The real
   command is a separate `react ID EMOJI`.
3. Why no error? Unknown `-x` words were not rejected, so a
   wrong flag was silently treated as text.
4. Why not caught before posting? Replies are queued and
   sent by the relay within minutes; nothing reads them back.

## Why tests missed it
No test passed a flag-like word to `done` or `defer`.

## Fix
tools/secretary: `done ID --react EMOJI [REPLY|-F FILE]`
reacts first (a failure changes nothing; GitHub keeps one
reaction per user and emoji, so a retry is safe), then
closes. Any other word starting with `-` right after ID
(except `-F`) is an error, exit 2, item untouched.
Tests and mutants: see tests/test_secretary_react.sh.
Cleanup: Claude edited five comments and added the +1
reactions at 22:50 CST. At 22:52, one minute after promising
the fix on #107, it repeated the mistake on #192 (the tool
still accepted the flag). The next session edited that one
at 23:22 CST. Lesson: a promised guard does not exist until
it is shipped; until then, double-check by hand.

## Prevention
Reject unknown flags in every CLI that turns free words
into posted text (lesson in wiki/lessons.md).
