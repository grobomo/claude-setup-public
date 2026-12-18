# Lesson: tag the peeled commit, and test each refusal rule on its own (#1297)

Topics: releases testing

Two things surfaced while building tools/cut-release.
- `git tag -a vX.0.0 vX.0.0-rc2` makes a tag OF a tag (git warns "nested tag"). A test that follows `^{commit}` still passes, so it hid the problem. Tag `RC^{commit}` and assert `cat-file -t TAG^{}` is `commit`.
- A "28 days apart" rule and a "same calendar month" rule overlap: any test with two dates in one month trips the month rule first, so the day rule looked untested. Put the dates across a month border (Oct 25 to Nov 4 = 10 days) so only the rule under test can fire.

Check: for every refusal, one test whose input breaks that rule only; run tools/run-mutation on each rule.
