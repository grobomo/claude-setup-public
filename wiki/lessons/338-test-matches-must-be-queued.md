# Lesson: a "does not match" test must be able to match (#338)

My first mutation (matching "#N" anywhere in a PR title instead of only at the start) passed all tests. The test PR "Fix thing for #301" named a card that was not in Queued, so it was ignored for the wrong reason. I then made card 301 Queued and the mutation failed the test.

Check: for every negative test, change the data so the positive case would fire, then confirm the negative still holds. Always run a mutation that loosens the rule, not only one that breaks it.
