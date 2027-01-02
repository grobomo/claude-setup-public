# RCA: a P0 supply key waited on a non-P0 card (#4784)
<!-- Index: RCA: P0 supply key held by a non-P0 card || fixed in #4784, part of #1728 -->

Found: 2027-01-01, planner draft dl-6ead3a98. Part of #1728. Same class as dl-6f800dd9 (split writer and tools/unblock-cards).

## Symptom
From the card text (#4784), not re-read live: dl-0f416749 (p0-support:split-loss) was held on #4597. #4597 is an assign-of-1199 card, not P0, itself blocked on two PRs. The 09:50 split logged 'Step key skipped: dl-0f416749 (#4597)'. So one P0 supply key waited for low-priority, blocked work.

## 5 whys
1. Why did the key wait? p0_step.py hold (#4247) held it while #4597 was open.
2. Why was #4597 enough? hold() took any open card the split named; it had no idea which cards are part of the P0.
3. Why did the split name it? The prompt said "if open work already changes the same files, file no card", with no priority rule.
4. Why no priority rule? #4247 was built against duplicate work in general; P0 order was not in its tests.
5. Why did nothing catch it? No test had a P0 on while a non-P0 card shared files.

## Fix
While the P0 file names card N, the router passes `--p0` (N and its p0-of-N cards) to hold. A non-P0 card does not hold the key; hold logs `KEY not held: card M is not P0`. The split prompt tells the run to build the key and let the non-P0 card rebase. No P0: unchanged. Test: tests/test_p0_step_hold_non_p0.sh.

Options weighed: drop holds for every non-P0 card (chosen, simplest, matches the card); order holds by priority (more code, no second case seen).
