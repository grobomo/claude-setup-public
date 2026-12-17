# Lesson: a diff guard should fail closed: count files and lines, and reject mode or rename headers (#1212)

A "one line only" check that just counts `+`/`-` lines misses new files, chmods and renames, which have no changed lines. Test those headers too, and treat an empty diff as a fail.
