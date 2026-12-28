# Lesson: a "string not in source" test must match the quoted token, not a bare substring (#3682)
Topics: testing

The check `"mlink" not in src` failed on a clean file because a docstring says "symlinks". Match the token as code writes it (`'"mlink"'`, with its quotes), then run a mutation that adds the token back to prove the check still fails when it should.
