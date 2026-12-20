# Lesson: a metric built on fallbacks should say which fallback each row used (#1564)
<!-- Index: Lesson 1564: say which source each wait came from -->
Topics: workers board-and-github

The merge-wait report takes the approval time from the approve mark, else a "Manager: OK" review, else createdAt. The last one overstates the wait (it counts review time too). Without a `from` column a p95 jump could be a real slowdown or just missing marks; the column tells them apart at a glance.

Check: every row of `tools/measure-merge-wait` ends in mark, review or created.
