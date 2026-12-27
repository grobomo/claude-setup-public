# Lesson: a "P0 keeps it" rule is proven by a case where the P0 must stop it, not only one where it keeps it (#3580)
Topics: testing router

When a rule says "the P0 pass keeps run X", a test that only checks X survives the pass also passes if the pass never stops anything. Add the twin case: same P0, but X no longer qualifies (the worker is unpinned), and X must be stopped. In #3580 the mutation that disabled the keep filter was caught only by that twin case (P3), not by the keep case (P2).
