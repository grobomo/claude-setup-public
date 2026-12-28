# Lesson: run tests/test_tools_readme.sh on a fresh main before you add a tool, it may already fail (#3650)
Topics: testing wiki-and-docs

Six tools on main had no line in tools/README.md, so the test the card named as "must pass" failed before any change. Adding only my own line would not have turned it green. I added the six one-line entries in the same PR and said so.

Check: `bash tests/test_tools_readme.sh` on a clean worktree of origin/main before the first edit.
