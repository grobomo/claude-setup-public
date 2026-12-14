# Lesson: add fields to a parsed status line before its last field (#430)

`secretary status` is parsed by sed in the wake script and end-anchored in tests (`*", stale marks 0"`). New fields went before the last one, so old parsers kept working. Before changing a printed line, grep who reads it.

**Lesson:** a mutation test on a shell wake script is cheap: delete the one clause, rerun, see exactly one test fail.
