# Lesson: replace a running root script by new file plus rename, never by writing into it (#3462)
Topics: security

A gsu step may only run allowlisted paths, so a rename needs a small pinned swap script. Pin the new file as NAME.new with gsu-file, keep NAME.old, then mv -f over NAME. Writing into the old file can break a running process.
