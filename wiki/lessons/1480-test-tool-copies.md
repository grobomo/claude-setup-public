# Lesson: a test that copies a tool into a temp dir must copy what the tool imports, and a check can prove it (#1480)
Topics: testing shell-and-scripts

A new `import` in tools/X broke every test that copies X without the new file (#1462, fixed in #1479), and a hand-kept test map did not run those tests on the PR. `tools/check-test-tool-copies` reads the tests' `cp` lines and X's imports (transitively), and `tools/run-local-tests` runs the tests that copy a changed tool. Strip `# comments` before matching `import` lines: the first version missed `import x  # why` and so missed the very case it was built for. Replay the real incident as a mutation to prove a new check would have caught it.
