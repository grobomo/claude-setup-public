# Lesson: a best-effort signal reads the db read-only and fails closed (#3101)
Topics: pain
Open routes.db with a mode=ro URI; on a missing db or sqlite error return False so no line is written and the merge never fails. "No evidence of a fix run" must mean a successful read, not an error.
