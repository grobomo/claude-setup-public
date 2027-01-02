# RCA 0195: watchdog PR alerts re-file to the manager after a defer (#4802)
<!-- Index: RCA 0195: watchdog PR alert re-file || OLD PR / STUCK PR items come back minutes after a defer -->

## Symptom
In 24 h to 2027-01-01 00:59 CST the office watchdog filed 239 PR alert items over 34 PRs (192 deferred, 31 done, 16 waiting). Three PRs had 28-30 items each. Items 10572, 10573, 10577 were deferred at 00:53-00:57 and re-filed as 10603-10605 by 00:59. Each item is a manager turn, which feeds the compaction loop.

## Cause chain (5 whys)
1. Why did the items come back? The alert key cleared for a run (a PR changed state, the age text moved) and returned; its streak restarted and at streak 2 `escalate()` filed a new item.
2. Why did the defer not stop it? `escalate()` never looked at the secretary: a deferred item of the same key was invisible, so a defer closed one item, not the key.
3. Why did an owning delegate not help? A delegate job that already owns the PR (its text names it) was invisible too; the alert key is text from worker-alarm, with no link to delegate keys.
4. Why was the defer note not used? Defer notes name the owner (`dl-` key, #4629) only for humans; nothing parsed them.
5. Why did nothing catch it? No signal counted items per PR or per owner, and the card that asked for a fix (dl-67fde994) got no card for 15 h.

## Fix (this PR)
Before filing an item (and the urgent item), `cover()` asks: does the deferred note name an open delegate with a card (or under 60 min old); was the key deferred under 60 min ago; does an open delegate's text hold the PR or card number. If so, no item, one `owned` event, and `--facts` shows "PR alerts owned: N by dl-X". A key whose owner has no card after 60 min still alerts, worded as a supply failure. It fails open on any read error.

## Not done
The same cover is not applied to the comment and ALERT-file tiers (they are capped per key and per day already).

## System that prevents it
Enforced by: modules/claude/office-watchdog/tests/test_pr_owner.sh (pre-push and CI) and cover() in modules/claude/office-watchdog/check-office.py
Proof signal: watchdog PR alert items per PR per 24 h: at most 1 (was 28-30)
Check: manual no command measures this signal yet, a person reads it
