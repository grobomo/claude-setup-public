# Lesson: a mutation that survives means the test setup is too weak, not the mutation too clever (#258)

For the security-guard "chat hits count only when drift exists" rule, I broke the code on purpose (hits always count) and the whole suite stayed green. The test for "hit alone, no drift: clean" used a chat item that an earlier step had already marked as seen, so the code under test never had a hit to count. The fix was in the test: use a fresh item, then mark it seen afterwards for the next test. The same mutation then failed test 28.

Check: run each mutation and read which test fails. If none does, ask what state the test starts in (seen caches, existing files) and whether the broken branch can even be reached from it.
