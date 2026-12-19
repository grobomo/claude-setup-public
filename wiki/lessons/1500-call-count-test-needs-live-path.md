# Lesson: a "no calls" test only proves a skip if, without the skip, the same input would make those calls (#1500)
Topics: testing workers

The first draft of the #1500 test gave the behind PRs a running CI. The sweep stops such a PR at "CI still running" before any gh call, so "0 per-PR calls" passed with or without the new skip: a test that could not fail. Making the behind PRs green (so without the skip they reach route-prs and the merge dry-run) and adding a "slot free: calls > 0" check gave the mutation something to catch.

How to apply: for a test that counts calls, add the opposite case (feature off: calls happen) next to it, and run the mutation. Also filter out calls that happen once per run (here the PR list, blockers and flakes), or the count mixes them in.
