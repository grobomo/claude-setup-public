# Lesson: a new README must also get one line in the shared README test, so "all files new" is not possible for a part with a README (#2982)
Topics: testing review

#2967 (PR #2618) added modules/monitoring/master-log-part-silent/README.md and one line in the LIST of tests/test_readmes_name_their_parts.sh. The auto-review asked to drop that line, since the card said "all files new".

The line is required: tests/test_every_readme_is_checked.sh (#2465) fails for any README outside wiki/ that is not in that LIST and has no line in tests/readme-checks-skip.txt. Removing it gives:

    FAIL: modules/monitoring/master-log-part-silent/README.md is not in the LIST of test_readmes_name_their_parts.sh and has no line in tests/readme-checks-skip.txt

The skip file is also an existing file, so either way one shared file gets one line.

How to apply: when a card says "no existing file edited" and the change adds a README, plan the one LIST line up front and say so in the PR body, with this test as the reason.
