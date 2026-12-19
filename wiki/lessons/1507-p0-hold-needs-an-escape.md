# Lesson: a hold that waits for a condition must also release when nothing else can use the worker (#1507)
Topics: workers

P0 mode held every fix run on a non-P0 PR until the P0 ended (#555). A worker with no P0 card to start then idled in p0-standby while its own PR sat sent back for hours (PR 1049, #1318). The hold was right for a worker that has P0 work; it was wrong for one that has none. Main's #1498 (decision 0126) released only conflict rebases; red-check fixes stay held on purpose. This card added the tick note (state busy, why standby-fix) and tests on top of that. The fix keeps the held fix in a per-worker list and lets assign() run it only after may() found no P0 card, so P0 cards still go first.

Check: when you add a "hold X until Y" rule, ask who is idle because of it and add the release for them, with a test for both the idle and the busy case.
