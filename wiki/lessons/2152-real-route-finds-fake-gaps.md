# Lesson: swapping a test fake for the real route finds bugs the fake was hiding (#2152)
Topics: testing failover

The failover harness had its own fence door that answered 409 before reading the request body. When it was swapped for the real hub (contract v6, #2134), promote's verify probe failed at once: it posted `{"text": ...}` to /journal, which the real hub refuses with 400 (unknown field) before it checks the epoch. The fake had hidden that bug since the probe was written. The real hub also writes a `fence.promoted` / `fence.demoted` event for every switch, which the fake never did, so event counts and the "no event below the new epoch" check had to allow for them.

How to apply: when the real part a fake stood in for lands, delete the fake in the same change and run every scenario. A scenario that turns red is usually showing a real difference, not a flaky test. Keep only the hooks the real part cannot give (fault injection, a field it does not have yet), and name each one in the file header.
