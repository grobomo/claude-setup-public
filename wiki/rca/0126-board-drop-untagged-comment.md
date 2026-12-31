# RCA: board drop closing comment starts with bare [L4], so drops return as secretary items
<!-- Index: RCA: board drop closing comment starts with a bare L4 tag, so drops return as secretary items || #4567 -->

## Symptom
board drop closing comment starts with bare [L4], so each drop returns as a secretary item

## Timeline
- 13:24-13:27Z (card #4567): 26 cards dropped with `board drop`.
- Right after: 26 secretary items (9196-9221) came back, each one a manager turn.

## Cause chain (5 whys)
1. Why 26 items? The secretary took each drop comment as a person's comment.
2. Why? The comment started with bare `[L4]`; TAG_RX in tools/board and the secretary's own-post filter accept only `[Ln name]` (lesson 1207).
3. Why bare? `board drop` built the comment with issue_tag(), which is meant for issue bodies and returns `[L4]` for the manager.
4. Why did the 1207 fix not reach it? #1207 fixed `gh issue comment` / `gh pr comment` calls; drop posts through `gh issue close --comment`, a different command.
5. Why did nothing flag it? tests/test_comment_tags.sh only scans `(issue|pr) comment` calls, so the close path was invisible to it.

## Why tests missed it
The scan regex matches `gh issue comment` only; `--comment` on `issue close` is not a match (grep -c drop in the test printed 0 on main).

## Why nobody noticed sooner (missing alarm?)
Drops were rare and one at a time; one extra secretary item looks normal. Only a batch of 26 made the cost visible.

## Fix
tools/board: new comment_tag() returns issue_tag() when it matches TAG_RX, else `[L4 board]`; drop uses it. issue_tag() stays for issue bodies.

## Prevention
tests/test_comment_tags.sh now fails on any `"--comment", f"{issue_tag()}` in tools/ or modules/, and checks comment_tag() matches TAG_RX for BOARD_AS unset, `L4` and `L3 claude2`. Both mutations (issue_tag() back in drop; comment_tag() returning the bare tag) fail the test.
