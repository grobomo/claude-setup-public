# Lesson: test "is this item still live" before the daily cap, and count only paid work (#1351)
Topics: workers testing

The review agent spent its cap of 10 briefs on PRs that were already merged, so live PRs waited. Free skips (merged, closed, superseded head) must run before the cap test and must not count toward it. Write the skip as a done row with a "reason" and count only rows without one.

Check: a cap test that only reads a single run is too weak. Add a second run with a bigger cap; a mutant that counts skip rows then briefs nothing and fails.
