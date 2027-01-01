# RCA: the office watchdog named a board card as the owner of a PR (#4877)
<!-- Index: RCA: watchdog owner matched a bare #N || #4877, part of #1728 -->
Topics: workers testing

Found: item 11215, "OLD PR: #4814 PR 4287 ... owner dl-dba03fa4 has no card after 41 h". Part of #1728.

## Symptom
A delegate text naming board card #4287 (closed) was taken as the owner of PR 4287. The real owner already had a card. A false supply alert cost a manager turn.

## 5 whys
1. Why the wrong owner? cover() in check-office.py matched both "#N" and "PR N" for every number in the alert.
2. Why "#N"? The alert holds two numbers: the PR's card (#4814) and the PR (4287); one regex was used for both.
3. Why did a board card match? Board cards and PRs share one number space, so "#4287" in a delegate text can be a card.
4. Why no test? test_pr_owner.sh had one key per number, never two keys on one number.
5. Why one key only? The fixtures copied the happy path; the clash needs two delegates.

## Fix
PR N is matched only as "PR N"; the PR's card only as "#M" from the alert. A key naming the PR ranks first. Test: two keys, one number.
