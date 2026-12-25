# Lesson: a mutant must change the value, not just the text, or it proves nothing (#3088)
Topics: testing

Two first tries at "restore the empty-string default" survived: `state or "" or os.path.join(...)` and `os.path.join("", ...)` both still give the same path, because `""` is falsy and `join` drops an empty part. The tests were fine; the mutants were no-ops. `state or "" and os.path.join(...)` really returns `""`, and the test caught it.

How to apply: before trusting NOT CAUGHT, evaluate the mutated expression by hand. If it still returns the same value, write a new mutant.
