# Lesson: a log line that names its source comment beats a second proof file (#5066)
Topics: security testing
`record-terms-acceptance --from` keeps login, comment_id and created_at of the earliest matching comment. Pick the earliest by (created_at, id), not list order, so a repeat run builds the same entry and stays idempotent.
