# RCA: nothing ran the sorter in closing mode (#4837)
<!-- Index: RCA: sorter never closes || fixed in #4837, part of #1728 -->

Found: planner draft dl-2a07ee21. Follows RCA approval-age-unmeetable (#4773).

## Symptom
#3998 was sorted bucket 3 "superseded by #4144" but stayed in Pending approval 36 h, so approval-age kept firing.

## 5 whys
1. Why still in Pending approval? Nothing called `board drop` for it.
2. Why? The only caller, p0-support autosort, passes --no-close (a read-only watch).
3. Why no other caller? The #4773 RCA listed "schedule it" as an open follow-up, not a card.
4. Why did nothing catch it? No test ran the sorter on a timer path; the record showed bucket 3 and looked done.

## Fix
- modules/clock/user-jobs-fast.d/sort-pending-approval-close: hourly, flock, runs the sorter with closing on. Bucket 3 is re-sorted each run until the drop works, so a failed drop retries.
- tests/test_sort_pending_approval_close.sh: the job drops a superseded card naming the newer one, retries after a failed drop, and leaves bucket 2/4 cards alone.

## Open
Bucket 1 (no steps file) is only logged; sending it back to the build flow needs a board action that does not exist yet: a follow-up card.

## System that prevents it
Enforced by: tests/test_sort_pending_approval_close.sh
Proof signal: Pending approval cards in bucket 3 older than 2 h, target 0
Check: bash tests/test_sort_pending_approval_close.sh
