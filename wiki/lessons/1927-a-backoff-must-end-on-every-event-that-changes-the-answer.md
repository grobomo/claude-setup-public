# Lesson: a back-off must end on every event that changes the answer (#1927)
Topics: workers
<!-- Index: Lesson: a back-off must end on every event that changes the answer (#1927) -->

The card writer's empty-split back-off (#1745) ended on one event only: a changed Plan comment (or 60 min). But a merged p0-of-N PR also changes the answer, because it unlocks the next step ("exit report" waited on a PR that had just landed). Workers sat in p0-standby for up to 45 min while the answer was already different.

Pattern: when a back-off hides a repeated question, list every event that can change the answer, and store what you compare when the back-off starts. Here the empty split stores the live p0-of-N cards (`live` in split-empty.json). The back-off ends when one of them is gone (merged, closed). A floor (`ROUTE_SPLIT_MIN_S`, 15 min) keeps a busy main from starting a split every tick.

Same card, second gap: the split ran only on a local p0-standby worker, so when every standby worker was remote it never ran. The job only reads and writes cards, so any free local worker can do it.

Check: tests/test_route_split_backoff.sh (D and E checks).
