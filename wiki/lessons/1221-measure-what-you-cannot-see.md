# Lesson: print the gap between df and du so a blind spot shows itself (#1221)

A monitor run as one user cannot read other users' files. Add one line "unaccounted = df used - du total": a big number tells the reader the cause is in a hidden place, instead of a clean-looking report that blames nothing. Also run the same unprivileged job under each account rather than adding root.
