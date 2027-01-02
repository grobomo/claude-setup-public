# RCA: office watchdog named a board card as the owner of a PR (#4877)
<!-- Index: RCA: Office watchdog named board card #4287 as owner of PR 4287: a bare ... || #4877 -->

Topics: workers testing

## Symptom
Office watchdog named board card #4287 as owner of PR 4287: a bare #N matched a PR number; no test had two keys on one number. Fix: match PR N only.

## Timeline
Item 11215 alerted 41 h after the PR opened; fixed in #4877.

## Cause chain (5 whys)
1. Why the wrong owner? cover() matched both "#N" and "PR N" for every number in the alert.
2. Why? The alert holds the PR's card (#4814) and the PR (4287); one regex served both.
3. Why did a card match? Cards and PRs share one number space, so "#4287" in a delegate text can be a card.
4. Why no test? test_pr_owner.sh had one key per number.
5. Why? Fixtures copied the happy path; the clash needs two delegates.

## Why tests missed it
No fixture had two keys on one number.

## Why nobody noticed sooner (missing alarm?)
The alert looked plausible (a supply failure); only a person comparing keys saw it.

## Fix
PR N matched only as "PR N"; the PR's card only as "#M" from the alert; a key naming the PR ranks first. Pinned by test_pr_owner.sh (two new cases).

## Prevention
Done: the two-keys-one-number test. Mutation shows it fails when bare #N matches again.

## System that prevents it
Enforced by: modules/claude/office-watchdog/tests/test_pr_owner.sh
Proof signal: false owner alerts per week: 0
Check: manual no command measures this signal yet, a person reads it
