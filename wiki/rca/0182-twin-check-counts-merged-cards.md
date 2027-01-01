# RCA: the twin check counted cards whose work was already merged (#4760)
<!-- Index: RCA: twin check counted merged cards || #4760, part of #1728 -->

Found: 2026-12-31, planner draft dl-054bfe9f (from #3941). Part of #1728.

## Symptom
After the twin-check tightening (#3941, merged 12-29 00:05 CST) half of the board's twin refusals were still answered "not a twin" by the manager: 10 of 20 since the merge (35 of 80 before). Each is a manager turn, and a missed answer drops a real card after 48 h.

## The 10 not-twin notes since the merge
- 4 follow up a card whose work is merged or in Verify (items 8614 8693 8896 9061).
- 5 share a file but do different work (8515 8874 8984 8991 9018).
- 1 is an RCA card against its own fix card (8669).

## 5 whys
1. Why refused? find_twin (tools/board) compares a draft with every open card from open_issue_rows.
2. Why are merged cards in that list? A card stays open in Verify and on the QA watch list until the user checks it, so its PR is merged but the issue is open.
3. Why did the follow-up look like a twin? A follow-up to merged work names the same files and the same key words by design.
4. Why did the replay test pass while the in-use rate stayed the same? The #3941 replay cases were pairs of open, unmerged cards (shared-word and crowded-path noise); no case had the older card in Verify, so the class that made 4 of 10 was never in the test data.
5. Why no catch? Nothing measured the in-use not-twin rate per class after the merge.

## Fix (this PR: class 1 only)
find_twin skips cards in Verify or on the QA watch list (merged_work_numbers), and leaves them out of the crowded-path count. Tests 31-33 in tests/test_board_twin.sh; a mutation that drops the skip fails them.

## Not fixed here (split)
- Class 2 (5 cards, same file, different work) and class 3 (RCA card against its fix card): the card text gives only item numbers, and the worker cannot read the board, so the 10+10 replay pairs could not be built. Next card: pull those pairs, add them as fixtures, then consider a rule for an "RCA" title prefix against the card the RCA names, and a stricter file-only match.
