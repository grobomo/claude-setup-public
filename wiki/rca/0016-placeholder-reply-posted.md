# 0016: "[claude] reply" posted as a real comment
<!-- Index: RCA 0016: "claude reply" posted as a real comment || (#235) -->

Found: 2026-12-12 ~15:40 CST, by me, reading the comments on #48 and #235 before answering.

## Symptom
Two public issue comments said only "[claude] reply" (#48, #235). The user saw a meaningless message from me.

## Cause chain (5 whys)
1. Why the comment? I ran `secretary done ID "reply"`.
2. Why that text? `secretary next` prints the usage hint `secretary done ID "reply"`, and I copied it as a command.
3. Why was it accepted? `done` and `say` posted any non-empty text.
4. Why no check? Empty text was refused; a placeholder word was not thought of.

## Why tests missed it
The tests only covered missing text, never a placeholder.

## Fix
`tools/secretary` refuses a body that is only a placeholder word (reply, why, text, ...), with or without the `[claude]` mark, in both `done` and `say`. Exit 2; the item stays open.

## Prevention
Tests 6c/6d in tests/test_secretary.sh. Checked by breaking it: with the guard off, 6c/6d fail.
Lesson in wiki/lessons.md.
