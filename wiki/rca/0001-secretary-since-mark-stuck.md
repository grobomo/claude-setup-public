# 0001: secretary "since" mark stuck
<!-- Index: RCA 0001: secretary since mark stuck -->

Found: 2026-12-10 CST, by Claude while checking #128 (a card
stayed "Waiting" after the user replied). Fix: ship 7a4f161.

## Symptom
New GitHub comments did not reach the secretary queue, so a
card the user had answered stayed in "Waiting on user".

## Timeline
- The `since:<repo>` mark (newest time already read) stopped
  moving at 05:30Z (about 23:30 CST the night before).
- Later replies were not picked up; noticed on #128.
- Fixed and shipped in 7a4f161 the same day.

## Cause chain (5 whys)
1. Why was the reply missed? collect asked GitHub only for
   comments newer than the mark, and the mark was old.
2. Why was the mark old? The final
   `INSERT OR REPLACE INTO meta VALUES(?,?) (key, started)`
   saved the new time under the wrong key.
3. Why the wrong key? The comment loop reused the name `key`
   for each comment id, overwriting the `since:<repo>` key
   set before the loop (name reuse in one long function).
4. Why were even the old-mark results incomplete? `gh_json`
   read only page 1 (100 comments, oldest first); with an old
   mark, the newest comments were on later pages.
5. Why was this possible? No check that the mark moves, and
   no paging in the gh helper.

## Why tests missed it
- Each test ran collect once, so a mark that never advanced
  looked the same as a correct one.
- The fake gh never returned more than one page.

## Why nobody noticed sooner
No alarm on a stale mark: the queue just looked quiet.

## Fix (7a4f161)
- Loop variable renamed to `ik`; the mark key is untouched.
- `gh_list` reads all pages (`--paginate --slurp`).
- Tests: collect twice (the mark must advance) and a paged
  fake gh.

## Prevention
- Done: this RCA process and the ship gate (#128, decision
  0038), so every fix asks "why" before it ships.
- Done: tests above pin both causes.
- Done (#130): stale-mark alarm. `secretary status` ends
  with "stale marks N" (watched repos whose mark is older
  than SECRETARY_STALE_MIN, default 30 min; collect runs
  every 2 min) and `next` warns on stderr. It compares with
  the clock, not with GitHub's newest comment: no extra API
  calls, and it also fires on a quiet repo where the mark
  is stuck.
- Pattern to watch: long functions that reuse a short variable
  name for two meanings.
