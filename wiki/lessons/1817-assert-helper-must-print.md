# Lesson: a test helper that only executes SQL prints nothing, so comparing its output always fails; read with a helper that prints (#1817)
Topics: testing workers

The router test's `sql()` runs a statement and commits; it never prints rows. My first check `[ "$(sql "select ...")" = u11 ]` failed although the code was right. Check what a helper returns before asserting on it (#1817 added `done5` for reads).

Also: reuse one rule across tools by importing it (`SourceFileLoader` + `exec_module` for a dashless script with a `__main__` guard) instead of copying a regex, so the merge sweep and start gate never drift apart.
