# Lesson: a cache that waits on expiry is slow on every poll; return the old copy and refresh behind it (#966)
<!-- Index: Lesson 966: stale-while-revalidate for the issue cache -->

The issue cache waited for GitHub whenever an entry expired (5 s), so a tap cost 1-3 s. Return the expired copy at once (up to a hard age cap) and refresh in a thread; the 5 s poll then shows the new copy. Two traps: a write must bump a generation so an in-flight refresh cannot refill the cache with a pre-write copy, and one reader per key stops pollers from piling up gh calls. Prove the speed with a stub that sleeps, and prove the mutation (no stale return) fails the test.
