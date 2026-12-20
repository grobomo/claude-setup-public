# Lesson: a shim must skip every copy of itself, not only its own file (#1613)
Topics: gh-shim

Skipping by `realpath` misses a second copy (a different file): two stacked shims exec each other and eat all RAM (RCA 0031). Skip any file carrying the shim's marker text, and export an env marker so a nested shim only execs the real tool.

Check: `bash tests/test_gh_shim_stacked.sh`.
