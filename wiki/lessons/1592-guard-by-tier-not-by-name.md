# Lesson: guard a review by the tier list, not by file-name patterns (#1592)
Topics: workers

review-worker-pr kept its own regex of "judging" tools (route-*, check-*, scan-*, .github/). It drifted from the tier lists in check-protected-paths and sent tier P work to the manager again. Ask the one checker (tools/check-protected-paths) and add only what it cannot know (the review and merge path tools).

**Lesson:** exit 4 means "tier P", not "error": accept 0, 1, 4 and fail closed on anything else.

**Lesson:** a mutation that is "not caught" can mean the code is redundant (here `and not guard`, since a guarded PR never reaches that line). Delete it instead of adding a test.
