# Lesson: a deny hook that anchors on the command start misses every wrapper; skip wrappers, then match the real command (#1751)
Topics: testing deploy-and-services

Source: #1751, #1597. The B6 hook matched only at the start of a shell segment, so `timeout 60 tools/hand-merge-pr`, `env ...`, `xargs ...` and `gh api .../pulls/N/merge` passed. Fix: drop VAR=, wrappers and their options first, then compare the command word. Test each wrapper by name; a mutation that disables the rule must fail the test.
