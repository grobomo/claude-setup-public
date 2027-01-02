# RCA: user-priority drafts sat pending planner 1231 min
<!-- Index: RCA: user-priority drafts sat pending planner 1231 min || #5052 -->
Correction: 2027-01-01 CST (direct chat)
Prevents: dl-bb0a1bff
Found: 2027-01-01, by the manager, card #4834. Fix: card #5052 (in parts).

## Symptom
Drafts dl-f7a31747, dl-dad06338, dl-f7fa9056 (compaction, the user's top priority since 2026-12-31 20:06) sat "pending planner" for 1231 min. Research drafts dl-4e35dc88, dl-c5bd3c3d, dl-e67f5515 went dead with "lane draft failed 2x: TimeoutExpired (budget 200s)" and were never revived after #4797 raised LANE_DRAFT_S to 600.

## Timeline
- 2026-12-31 20:06: the user names compaction the top priority; the manager files it as --draft --priority user rows.
- 2027-01-01: the manager finds them still uncarded (1231 min); the user asks to prevent it (#4834).
- 2027-01-02: #5052 ships the first part (this page, the draft gate).

## Cause chain (5 whys)
1. modules/runner/start-planner-run step 1 skips everything when supply >= floor (decision 0246); queued_ok was 204, so the planner never ran.
2. The router calls the planner only inside file_standing_card when no standing card is due (tools/route-cards-to-workers, decision 0099): drafts have no trigger of their own.
3. tools/delegate accepted --priority user drafts, so the user's top priority could wait on that planner.
4. Dead keys are final; a cap change does not re-queue them.
5. Nothing alarms on a draft's age (no watch-note age check for drafts).

## Why tests missed it
Tests covered the planner when workers starve and the draft gate for plain text; none had a full supply plus an old draft, or a user draft.

## Why nobody noticed sooner (missing alarm?)
No alarm on draft age (Why 5); the manager saw it by hand.

## Fix
Part 1 (#5052): tools/delegate refuses --draft with --priority user, or a TEXT that opens with "P0", unless TEXT is a full spec (Why 3). Pinned by tests/test_delegate_user_draft_gate.sh. Whys 1, 2, 4, 5 stay open: see Prevention.

## Prevention
- Done: the user/P0 draft gate (tools/delegate, #5052).
- Open (card #5052 Steps 2-3): a planner queue file and a queue pass not gated by starvation (Whys 1, 2).
- Open (Step 5): re-queue a dead timeout key once after a cap change (Why 4).
- Open (Step 6): a draft older than 2 h (user/P0: 30 min) opens a watch note (Why 5).

## System that prevents it
Enforced by: tests/test_delegate_user_draft_gate.sh
Proof signal: user or P0 draft rows filed without a full spec per week: 0
Check: bash tests/test_delegate_user_draft_gate.sh
