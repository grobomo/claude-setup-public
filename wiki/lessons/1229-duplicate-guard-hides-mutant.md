# Lesson: a guard written twice makes its mutation check pass falsely (#1229)

In tools/link_paths.py the "already a link" guard lived in SKIP_RE and again in the split inside `plain()`. Dropping one copy changed nothing, so the mutation check survived and the test looked weak. The second copy was dead code: SKIP_RE removes links before `plain()` ever sees the text.

- Rule: when a mutant survives, first check whether the guard exists twice before adding tests. Keep one copy, then mutate it.
- Check: `tools/run-mutation FILE OLD NEW -- TEST` prints CAUGHT.
