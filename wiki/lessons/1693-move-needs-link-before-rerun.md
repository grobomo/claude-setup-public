# Lesson: a move tool must write its "already moved" marker on the source, and say loudly when only half is done (#1693)
Topics: board

Filing the new card and commenting on the old one are two calls; the comment is the only idempotency marker, so a failed comment means a re-run duplicates. The tool reports that case with the ref to paste, instead of hiding it.
