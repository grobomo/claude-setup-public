# Lesson: delete a customer's log lines by exact JSON field, never by substring (#3746)
Topics: security wiki-and-docs

Issue "#7" is a substring of "#77"; match the parsed "issue" field exactly and keep unparseable lines, so a deletion request cannot remove another customer's record.
