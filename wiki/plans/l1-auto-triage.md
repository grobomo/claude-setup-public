# Plan: L1 does the repeated triage steps (#240)

Status: draft 2026-12-13. Step 1 core built (#240 PR: tools/set-issue-priority, L2 sets an empty Priority, `L1_SET_PRIO=0` turns it off). App "Auto" form choice built in #500 (first and default; Auto writes no Priority, L2 fills it). Still open: steps 2 (brief: dispatch already does it, decision 0048) and 3 (step 3 built in #480: `l1_question.py`, plain triage of a user question now runs the ask path, log field `auto_ask`; scorecard line "L2 answers" added (#501); off switch `L1_ASK=0`). The user chose "all 3" on #240; order: priority, worker briefs, wiki-first answers.

## Today (checked 2026-12-13)
- `modules/l1-support/triage-issue-with-l1` (quarantined Sonnet) posts "[L1] Suggested priority Px" plus related issues; run-secretary.sh calls it for each new user issue.
- The Priority issue field is set by hand (or by the app's new-issue form; default P3 until #500, now Auto). `tools/copy-priority-labels-to-field` already holds the `setIssueFieldValue` call and the "never overwrite" rule.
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
