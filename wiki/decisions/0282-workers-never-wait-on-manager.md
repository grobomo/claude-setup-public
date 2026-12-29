# 0282: workers never wait on the manager: meter first, then the review agent in stages
<!-- Index: 0282: workers never wait on the manager || #3957, RCA 0037 -->
Topics: workers review

Status: accepted 2026-12-29 (manager, on merge of PR 3634); was proposed 2026-12-29 (manager, card #3957; manager accepts on merge). Card #3957, from the user on 2026-12-28 23:19 CST: "can you address the root cause of workers waiting on you with automation?".

## Context
Workers sit idle while PRs, cards, flags and secretary items wait on the manager ([RCA 0037](../rca/0037-workers-wait-on-manager.md)). Every case the machines cannot settle falls back to one reviewer, and no meter counts the wait. The review agent built to share the load (#1175) has been in dry run for 12 days.

## Options
From RCA 0037 (with research, rule 7):
- A. The review agent in stages: briefs on the 1-minute lane and live (stage 1), then an "ok" draft approves outside tier S (stage 2).
- B. A machine check for pin-only PRs (a tier S change).
- C. Planner supply: repost kept drafts, block overlapping items instead of skipping them, fix claim-gate refusals.
- D. A manager-wait meter and alarm.
- E. Keep main green: map README name tests by folder.
- F. A second manager session that also reviews.

## Choice
D first, then A stage 1, verdict logging, E, C, spec cards to workers, bot PR owner loop, A stage 2, and B as an approval for the user. Order and test for each card: [plan 3957](../plans/3957-workers-never-wait-on-manager.md). F is rejected.

## Why
- D measures every later card, and it is the class guard: any new wait path shows up on the meter.
- Community opinion (Reddit r/EngineeringManagers, not official docs): "You are the final gate, but should not be the only gate". Risk-based review with a cycle-time meter, plus supply fixes, because "auto approval for low risk PRs" alone still left that team blocked. Sources are in the RCA.
- Stage 2 waits for a sample gate (50 logged finals, no "ok" draft overruled). Today a send-back logs as "superseded", so the 62 agreements are a floor, not an error rate.
- F would add a second manager task line (decision 0124 keeps it the one exempt source) and a second tier S reviewer (decision 0136). B changes a tier S gate, so only the user can say yes, and nothing waits on it.
