# Lesson: a block-reason check must know every kind of blocker the system has (#4948)
Topics: workers testing

#1675 limited `board block` reasons to #N / PR N; delegates (ledger keys, no card yet) were then unblockable. When you restrict input to what a reader can parse, list every blocker kind and teach the reader each one. Check: a test per kind (accept, refuse, lift).
