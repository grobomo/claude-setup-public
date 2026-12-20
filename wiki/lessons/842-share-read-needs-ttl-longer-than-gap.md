# Lesson: a shared read only helps if its TTL covers the gap (#842)
<!-- Index: Lesson 842: a shared read needs a TTL longer than the gap -->

Two tools read the same board copy (TTL 30 s) but ran minutes apart in one tick (the router sits between them), so each did its own read.

**Lesson:** before adding a cache, measure the gap between readers. Set the TTL for the readers that need it (here 120 s via env), not globally, and keep write-invalidation so a changed board is still re-read.
