# RCA: the manager ran the Deep GitHub review by hand (#4755)
<!-- Index: RCA: manager ran the chore review by hand || #4755, part of #1728 -->
Topics: workers wiki-and-docs
Correction: 2026-12-31 20:06 CST
Prevents: dl-8c384ae2 (chores become scheduled agents; the secretary stops handing chore kinds to the manager)

Found: 2026-12-31 20:06 CST, by the user, direct chat. Part of #1728. Written by a worker from the planner draft dl-f7ed7f43; the fix is a separate card.

## Symptom
Card #4701 "Deep GitHub review" was open 19:33-20:08 CST (35 min, 11 comments) and the manager ran it by hand. Hand work in the last 24 h: 6687 calls, 1439 min. User, direct chat 20:06:02 CST, verbatim: "skip rje gothub review, make an agent to do it on regular basis. same for wiki review and all other tasks. you dont do any work except make shre all agents are working and aligned with my goals"

## Timeline
- 2026-12-30: the no-hand-work rule is set.
- 19:33 CST: the secretary's 6-hourly item becomes card #4701; the manager starts the 7 steps.
- 20:06:02 CST: user correction.
- 20:08 CST: card #4701 closed.

## Cause chain (5 whys)
1. The manager ran it because the secretary's REVIEW_TEXT (tools/secretary:1196) hands the manager a 7-step "Deep GitHub review" item every 6 h.
2. That item was written before the no-hand-work rule (2026-12-30) and no one re-checked the existing item kinds against the rule.
3. modules/phase5/report-tasks.json:22 already lists github-review as an llm task, so the chore has two paths and the manager one was never retired.
4. The hand-work hook only warns per call, and the manager followed the item's step list over the newer rule.
5. No test maps each secretary item kind to "manager decision" or "chore", so a chore kind can reach the manager unseen.

## Why tests missed it
No test reads the secretary's item kinds and classifies them. Nothing compares the manager's queue with the no-hand-work rule.

## Why nobody noticed sooner (missing alarm?)
The hand-work counter exists (6687 calls, 1439 min) but only warns; it has no limit per chore kind. Only the user saw the 35 min card.

## Fix
None in this page (docs only). The fix is dl-8c384ae2: the review, the wiki review and the other chores run as scheduled agents, and the secretary stops handing them to the manager.

## Prevention
- dl-8c384ae2: chores become scheduled agents; the manager only checks that all agents run and match the user's goals.
- Planned, card to be filed by the planner: a test that maps every secretary item kind to manager-decision or chore and fails on a chore kind addressed to the manager.
- Planned: remove the duplicate manager path for github-review once the agent runs it (one path, report-tasks.json).
