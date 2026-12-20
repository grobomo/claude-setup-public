# Lesson: any tool that moves a PR head must ask the live batch token first (#1705)
Topics: merge

update-branch on a PR held by a batch token changes its frozen head and fails the batch. Fail toward not touching: an error reading the token means skip.
