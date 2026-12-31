# 0316: Worker-run GitHub and wiki reviews, with a manager spot-check that ramps down (#4466)
<!-- Index: 0316: Worker-run reviews with a manager spot-check (#4466) || proposed, part of #1728 -->
Topics: workers board-and-github

Status: proposed 2026-12-30. Part 1 of #4466 ships the numbers and the two tools; the job, secretary and howto changes follow (see "Split").

## Context
Today the manager does the deep GitHub review (secretary item, 9 manual steps, every 24 h). Review is routine, so a worker can do it; the manager should only check a sample. Sources: doc-staleness review practice (review the least recently reviewed page, and pages changed since their last review, first); audit sampling and trust ramps (check everything at first, relax only on a clean record, snap back on a failure).

## Options
a) Keep the manager as reviewer. Costs manager time each day; no change.
b) Worker reviews, manager checks every run. Safe, but the same manager time.
c) Worker reviews, manager checks a sample that shrinks with a clean record and resets on any miss. Chosen.

## Choice
c.
- Schedule: GitHub review and wiki review each every 12 h, as worker runs, offset by 6 h (one worker run at least every 6 h), 3 h cap per run.
- Order of work: `tools/review-coverage` keeps (part, last reviewed, version seen). Parts changed since the last review come first, then least recently reviewed. A run stops at its limit and records what it covered.
- A finished worker review queues one item "check worker GitHub review #N" (the secretary queues no review item itself).
- Trust ramp (`tools/grade-worker-review`; the manager records agree, missed:LINK or wrong:LINK): the first run is a one-time manual baseline (check every run). Then check every run until 3 agrees in a row, 1 run in 2 from 3 agrees, 1 run in 4 from 6 agrees. Never less than one check a week. Any missed or wrong grade resets to every run.
- Pain signals (routed to the manager, never pushed to the user). Each needs an owner and a test: a fixture that fires it and a clean one that stays quiet.

| Signal | Threshold | Owner |
|---|---|---|
| Review late | no finished review for 18 h (1.5 x the 12 h period) | the clock job |
| Found nothing while the report has rows | 0 found 2 runs in a row | the grader |
| User comment unanswered | older than 12 h (one period) | github-review-report |
| Miss found by the manager | any `missed:` grade | grade-worker-review (resets the ramp) |
| Grade trend falling | 2 non-agree in the last 5 grades | grade-worker-review |
| Fleet busy under 60% | worker busy share under 60% over a day | scorecard |
| Fix-cap hits per day | 3 or more | scorecard |
| User corrections per day | 2 or more | scorecard |
| Card cycle time | median over twice last week's | scorecard |

The numbers are first guesses: change them with a new record after a month of grades.

## Why
A sample that shrinks only on evidence keeps manager time low and still catches drift; a reset on one miss keeps the trust earned, not assumed. Alternation every 6 h means the reviews never compete for one slot.

## Split (what is not in part 1)
1. Job files `github-review` and `wiki-review` (+ .json, test, conf): start a worker run every 12 h, 6 h offset.
2. Secretary: stop queuing the review item; queue "check worker GitHub review #N".
3. Rewrite wiki/howto/github-review.md as the one worker procedure; add wiki/howto/wiki-review.md.
4. A tool that computes the pain signals above, with a fixture test each.
