# Lesson: a per-file loop that spawns head, grep and basename costs more than the rest of the suite (#2476)
Topics: testing

test_lessons_layout looped over 1450 lesson files with `basename` and `head | grep` per file: about 14 s CPU of 14.3. Bash `read` and `${f##*/}` spawn nothing: 0.9 s CPU, same 7 checks. Time each block before cutting; the big cost was the repo-state loop, not the git setup.
