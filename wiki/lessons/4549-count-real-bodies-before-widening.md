# Lesson: before widening a parser to new forms, count them in real data; it can show which form must win (#4549)
Topics: testing workers

The plan said "first Test, Tests or Testing heading with text". Counting the last 200 merged PR bodies showed 139 of 141 "## Test" headings sit before a "## How to test" and hold test output, so "first wins" would have posted test output as Verify steps. How to test now wins; the other forms are a fallback (wiki/rca/0123-merged-pr-test-heading.md).
