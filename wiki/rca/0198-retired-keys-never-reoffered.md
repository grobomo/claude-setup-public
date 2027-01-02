# RCA: 14 retired delegate keys were never re-offered or closed
<!-- Index: RCA: 14 retired delegate keys were never re-offered or closed || #4818 -->

## Symptom
The watchdog raised RETIRED-KEY on every run (items 9975, 9989) for 14 delegate keys that modules/runner/p0_step.py retired after 2 claims with no post: dl-0ea049ca dl-1488b399 dl-19b03b81 dl-54d53368 dl-6170f2c5 dl-62689361 dl-7709a7a3 dl-d0f43775 dl-d1b2c3c3 dl-d444328c dl-d6bdc81b dl-d7c2a383 dl-e4c4c9e1 dl-ff2e8d4f.

## Cause chain (5 whys)
1. Why retired? Each key was claimed twice by a split run and no post followed (p0_step.py pick: count >= P0_STEP_MAX_CLAIMS, default 2).
2. Why no post? The claims were spent on split runs that never ran to a post: the split skipped the key (open work on the same files, RCA 0082 for dl-0ea049ca) or the key was held by unrelated work. This is the same cause as dl-0f416749 (RCA 0184): one supply key waiting on low-priority or blocked work, the claim counted anyway.
3. Why did nobody re-offer them? `p0_step.py reset` exists (#4247) but is a one-shot a person must run; nothing runs it.
4. Why did nobody close them? `tools/delegate --done KEY` is also by hand; the alarm names the keys but owns none of them (lesson 4447: a row or an alarm is not an owner).
5. Why did the system let it happen? RCA 0176 gave retired keys a card filer (#4741), but keys already retired before it, or twins, sit with a count at the limit and no decision; a claim that was a skip still counts as a claim.

## What the system lacked
A claim spent on a split that did not run should not count toward retirement, and a retired key needs one owner that decides re-offer or done.

## Per-key check (main at this PR, read-only)
Named in shipped code or wiki (likely done or carded, --done candidates): dl-0ea049ca (RCA 0082), dl-19b03b81 (wiki/rca/planner-part-reason-lost.md), dl-54d53368 (tools/secretary), dl-7709a7a3 (RCA 0091), dl-e4c4c9e1 (RCA 0037, plan 3957), dl-62689361 dl-d0f43775 dl-d1b2c3c3 dl-d444328c dl-d7c2a383 (RCA 0176, carded by #4741).
Named nowhere on main (wanted, reset candidates): dl-1488b399 dl-6170f2c5 dl-d6bdc81b dl-ff2e8d4f.
The worker could not read the delegate feed (outside the clone), so each verdict needs one look at the key's text before the state command runs.

## Gap: this RCA does not clear the alarm
The card's done-when (RETIRED-KEY stops for all 14 keys) is NOT met by the RCA alone. Only a person (or the follow-up card) can run the state commands; no worker may touch the live feed. Until then the watchdog keeps raising RETIRED-KEY for the 14 keys.
Reasons for --done, per key (each after one look at the key text):
- dl-0ea049ca: done, RCA 0082
- dl-19b03b81: done, wiki/rca/planner-part-reason-lost.md
- dl-54d53368: done, tools/secretary
- dl-7709a7a3: done, RCA 0091
- dl-e4c4c9e1: done, RCA 0037 and plan 3957
- dl-62689361, dl-d0f43775, dl-d1b2c3c3, dl-d444328c, dl-d7c2a383: done, carded by #4741 (RCA 0176)
Command per key: tools/delegate --done KEY --why "REASON above"
Reset (dl-1488b399 dl-6170f2c5 dl-d6bdc81b dl-ff2e8d4f, not named on main): python3 -I modules/runner/p0_step.py reset; it re-offers every retired key, so run the --done commands first.

## Fix
- Now: the per-key commands in PR "Needs the manager" (reset or --done).
- Long term (follow-up card): a skip that names no open card should not count as a claim, and the retired-key filer should also cover keys retired before #4741.

## System that prevents it
Enforced by: tools/worker-alarm (RETIRED-KEY holds until a card, commit or reset clears the key) and modules/runner/p0_step.py file-cards (#4741, one card per retired key)
Proof signal: retired keys with no card or reset after 24 h, RETIRED-KEY count: 0
Check: manual no command measures this signal yet, a person reads it
