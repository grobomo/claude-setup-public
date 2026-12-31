# Lesson: a list of "already filed" must match every label the filer writes, and a test must run the second pass (#4334)
Topics: workers

The split filed assign-of-M cards but its next run looked only for p0-of-N, so it re-proposed them as twins. When code files things under more than one label, the reader must look under all of them; the test that proves it runs the filer, then the reader, not one pass alone. See wiki/rca/0097-split-misses-assign-cards.md.
