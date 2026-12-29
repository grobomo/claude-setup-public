# Lesson: a fallback post must respect the same claim limit as the post it replaces (#4077)
Topics: testing

The facts-only reflection fallback put every fact line in one post and was refused over 15 claims. Read the limit from its owner (tools/check-claims) and chunk, and test with a list above the limit, not one or two lines.
Check: tests/test_post_daily_reflection.sh "#4077".
