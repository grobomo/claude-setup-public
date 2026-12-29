# Lesson: a fake that accepts any label cannot catch a label that does not exist (#4102)
Topics: testing board-and-github

The #4036 alarm called `board add ... --label P0`; the test's fake board only logged arguments and even asserted the flag, so 10 real failures went unseen. Run the real tools/board against a fake gh that refuses labels not made by `gh label create`. Also never print `str(e)[:160]` of a message that starts with the whole command line: put rc and the stderr tail first.

Check: tests/test_router_bad_command_label.sh; RCA 0050.
