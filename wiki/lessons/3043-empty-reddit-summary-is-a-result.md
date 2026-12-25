# Lesson: a Reddit summary with only a search header is a result to record, not a reason to retry the same way (#3043)
Topics: wiki-and-docs workers

Both #3042 queries came back as a bare search header (no threads, no comments), the same as #3024. Record "returned nothing" with the comment id, close the pending text, and point the open item at the reader, not at yet another query.
