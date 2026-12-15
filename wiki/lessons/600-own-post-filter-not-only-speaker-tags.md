# Lesson: an own-post filter must not rely only on speaker tags (#600)

The secretary skips comments that start with one of our speaker tags (`[claude]`, `[L3 claude3]`, ...), so it never mistakes our own posts for the user's answer. But the board also posts as the user's GitHub account, and its "How to test #N:" block (`post_test_steps` in tools/board) can arrive with no tag. The filter let it through and it counted as a user answer (item 1692 on #536). Fix: `ours()` in tools/secretary also matches a body that starts with "How to test #N". Test: a tagless "How to test #536" comment in tests/test_secretary.sh must not appear in `collect`.

Check: list every kind of post your own tools make, and for each one ask "does the filter recognise it without a tag?". When both you and the human post from one account, a tag is only a convention, so also match the known shapes of your own posts.
