# Plan: L1 does the repeated triage steps (#240)
<!-- Index: L1 does the repeated triage steps (#240) || (L1 = now L2) draft: priority, worker briefs, wiki-first answers -->

Status: done 2026-12-15 (#240). Step 1 built (tools/set-issue-priority, `L1_SET_PRIO=0` off; app "Auto" form choice #500). Step 2 (brief) is done by dispatch (decision 0048, l1-dispatch.md). Step 3 built (#480 `l1_question.py`, off switch `L1_ASK=0`, scorecard line #501).

## Today (checked 2026-12-13)
- `modules/l1-support/triage-issue-with-l1` (quarantined Sonnet) posts "[L1] Suggested priority Px" plus related issues; run-secretary.sh calls it for each new user issue.
- The Priority issue field is set by hand (or by the app's new-issue form; default P3 until #500, now Auto). the removed `tools/copy-priority-labels-to-field` (#1023, see git history) held the `setIssueFieldValue` call and the "never overwrite" rule.
- Worker briefs (#239 route-start needs a "[claude] Plan:" comment) are written by me for every card.

## Step 1: L1 sets the priority
- The app form gets "Auto" as its first and default choice: the issue is created with no Priority. P0-P4 still work as before. "Not set" now means "the user did not choose".
- After its reply posts, L1 sets the field only if it is still empty, only to P1-P3 (L1 never sets P0; P0 stays a human call, URGENT still raises a reminder). A shared helper `tools/set-issue-priority` (move the code out of copy-priority-labels-to-field) does the set, with the "keep if set" check right before the mutation.
- The reply says "[L1] Set priority P2 (change it any time)" or "Suggested ... (kept yours: P1)".
- Tests (fake gh): empty -> set; already set -> kept, no mutation; L1 says P0 -> set P1 + "suggests P0" in text; other field values present -> skip (setting may replace them, same as the migration tool); firewall refusal -> no set. Mutation: drop the "still empty" check -> test fails.

## Step 2: L1 drafts the worker brief
- When I queue a card for a worker (`board worker-ok N` or the router's pick), L1 writes a draft brief: summary, files likely involved (grep for words of the title in the repo, list only paths that exist), related cards, out of scope.
- The draft posts as "[L1] Draft brief"; it is not a Plan. I check it and post the "[claude] Plan:" myself (route-start still needs mine), so a wrong draft cannot start work.
- The same step that marks a card worker-ok posts the Plan, or the router skips it (fixed in #239: a card with no Plan no longer blocks the queue).
- Tests: every listed path exists; no secrets/paths outside the repo (firewall scan); route-start ignores "[L1]" comments.

## Step 3: wiki-first answers
- Questions ("why", "how", "what does") from the user go to `triage-issue-with-l1 ask` before me; its answer is labelled "Claude will check it" (already so).
- I still confirm or correct each answer; the daily reflection counts how often L1 was right, so we know whether to trust it more.
- Tests: question detection on 10 real past titles (expected yes/no list); non-question -> triage mode.

## Out of scope
Decisions, code review, shipping, security: stay with me (#240 reply).

## Rollback
Each step has its own off switch in claude-wake.env (`L1_SET_PRIO=0`, `L1_BRIEF=0`, `L1_ASK=0`); app "Auto" can be removed by one ship.
