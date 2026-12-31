# RCA: A secretary done or defer note named a dl- key that delegate.jsonl ...
<!-- Index: RCA: A secretary done or defer note named a dl- key that delegate.jsonl ... || #4629 -->

## Symptom
A secretary done or defer note named a dl- key that delegate.jsonl does not hold, so the reader could not find the job

## Timeline
Card #4629 (part of #1728) found it by reading close() in tools/secretary: the note rule (#4416) accepted any dl- text, and a test note named a key no row held.

## Cause chain (5 whys)
1. A reader of a done or defer note follows its dl- key to the job.
2. Nothing checked the key against delegate.jsonl.
3. #4416 only asked that a chat close name a result; its pattern needed 8 hex digits but not a real row.
4. Other branches (defer, review-notes) had no key rule at all.
5. The key was treated as free text, not as a reference.

## Why tests missed it
The close tests used a made-up key and only checked the shape.

## Why nobody noticed sooner (missing alarm?)
No alarm reads notes; the miss shows only when someone follows the key.

## Fix
close() calls no_unknown_dl_key before any write: every dl- token in a note must be dl- plus 8 hex digits and a key of delegate.jsonl (STATE_DIR, else the state_dir() folder). Exit 2, token named. tests/test_secretary_note_keys.py covers it.

## Prevention
Any new reference kind a note may name gets a lookup in close(), once, not per command.
