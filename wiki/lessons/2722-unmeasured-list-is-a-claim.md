# Lesson: an "unmeasured" list is a claim, so pin it to the spike with a test (#2722)
Topics: testing runner

A spike proves a cap mechanism works (timeout exit 124), not that the number is right. Drop a field from "unmeasured" only for what the spike proved, keep the number, and add a test that reads the howto line so the list cannot drift from the evidence. Gotcha: restoring a mutation with `git checkout FILE` also throws away your own uncommitted edit to that file; copy it aside first.
