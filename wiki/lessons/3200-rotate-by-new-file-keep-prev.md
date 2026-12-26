# Lesson: rotate a hash chain by creating the next file with O_EXCL and prev = hash of the old last line (#3200)
Topics: pain

A full segment is never renamed or rewritten (chattr +a forbids it). The next file is made with O_CREAT|O_EXCL, so a second rotation onto an existing name raises FileExistsError instead of overwriting. Its first line keeps prev = hash of the old last line, so the chain stays one chain and an edit in a sealed file breaks the next segment's first prev. Mutation: resetting prev to genesis at the boundary fails verify_dir.
