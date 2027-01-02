# Lesson: a bare #N can be a card or a PR; match a PR only as "PR N" (#4877)
Topics: workers testing

Board cards and PRs share one number space. Matching "#N" against owner text found a closed card, not the PR's owner. A test for a lookup by number needs two keys on one number. See wiki/rca/0215-watchdog-owner-card-vs-pr-number.md.
