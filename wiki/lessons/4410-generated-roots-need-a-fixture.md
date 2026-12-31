# Lesson: a generated view needs a fixture test of its labels, not only a drift test (#4410)
Topics: wiki-and-docs testing

The drift test of #4408 proved the view equals a fresh render, so it passed while the render itself printed odd roots ("started on demand by systemd", a phrase cut mid-word with a trailing space). A drift test checks consistency, not correctness. Fix: map free-text starters to real parts and cut at word boundaries, and add a small fixture source whose expected roots the test asserts.
