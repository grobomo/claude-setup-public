# Lesson: a cleanup tool that deletes a file should refuse, naming the reader, when a file it does not own still reads it (#2963)
Topics: testing workers

retire_steps dropped only the test and conf lines it knew about (#2214), so PR 2532 deleted wiki/queue/2782.steps while tests/runner/test_probe_claude_p_system_unit.sh still read it, and the PR went red. Guessing how to edit someone else's test is unsafe; grepping for the path after the known edits and stopping with "file:line" is cheap and leaves the fix to a person. Match the name with a digit guard (`(?<!\d)queue/7\.steps`) so 17.steps is no hit.
