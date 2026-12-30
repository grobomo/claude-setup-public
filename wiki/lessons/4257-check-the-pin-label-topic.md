# Lesson: a pin label needs a topic check and a report on the pinned card itself (#4257)
Topics: workers

The pin pipeline reported on pin cards and PRs only, so #1199 looked silent while 31 pin cards closed; and nothing stopped assign-of-N on off-topic cards. Report on the pinned card daily, and check the label against a topic list at the one place that adds it (tools/board add).

Check: `bash tests/test_assign_progress_post.sh`.
