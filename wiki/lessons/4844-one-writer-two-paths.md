# Lesson: one writer for a file that two paths produce (#4844)
Topics: shell-and-scripts

When a state file is written on compaction and on restart, put the writer in one function and call it from both paths; a second hand-made copy drifts and the restart path silently loses the resume point.
