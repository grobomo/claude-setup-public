# Lesson: test a text gate against the real text every poster sends, not only hand-made samples (#1646)
Topics: testing

The evidence gate (#1607) was tested with made-up replies, so nobody saw that `board verify` always appends "Tap ok if it works", and "works" is a trigger word: every verify was refused. A fixture built from the poster's real output (here post_test_steps) would have caught it before merge. Second half: a failure that only logs is silent; the merge sweep now queues an alert when verify fails.

Update (#4462): a model hook must judge the same stripped text as the rule checks. Test it with a fake hook that saves its input, fed the real poster shape (Done line, steps, Evidence).
