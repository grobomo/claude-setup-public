# Lesson: a filing tool must look for an open job of the same kind, not only check the job's own text (#4961)
Topics: board-and-github
<!-- Index: Lesson 4961: dup takeover check || tools/delegate -->

The fix-cap check read the review items but never looked for an open takeover of the same PR, so two cards took over PR 4321. Now tools/delegate scans open cards and pending ledger rows and exits 2; --also-open overrides.
