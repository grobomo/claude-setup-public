# 0310: planner supply fix: full-spec delegates skip the draft
<!-- Index: 0310 planner supply fix || dl-aa70087f -->
Topics: workers

Status: proposed

## Context
RCA wiki/rca/planner-supply-below-inflow.md: 159 delegates in, 41 keys out per day; one LLM draft per tick with an ask cap near 2.

## Options
- (a) A "Plan:" delegate that is already a full spec (title, Step N, Files, Done when) becomes an item as is, no draft. Cost: a regex; no model time. Risk: a spec the manager wrote badly is posted without the planner's check; the claim gate, PII scan, main-log and open-card checks still run.
- (b) Idle p0-standby workers draft cards from the feed in parallel. Most capacity, but needs router and claim-gate changes outside the two allowed files, and concurrent posts on one P0 card.
- (c) Planner, router or claim-gate keys go first in feed order. Changes which keys move, not how many: outflow stays 41 a day.
- (d) A smaller draft per item. The fixed part of a draft (reading the feed) dominates; shrinking per-item work moves the cap from 2 to maybe 3. Prompt changes are hard to prove.

## Choice
(a). It removes the double work found in why 3, uses no model time, and the replay shows 285 keys posted in a day against 159 filed (old rule 41). Non-spec delegates and assign ticks keep the draft path unchanged. (b) is the next step if inflow of non-spec delegates still outruns drafts.

## Community check (rule 7)
Reddit: asked via broker. No GitHub project found for this repo-specific planner; the pattern is the common "skip the expensive step when the input is already in final form" fast path.

## Undo
Revert the PR; drafts resume for every key.
