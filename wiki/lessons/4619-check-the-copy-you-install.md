# Lesson: check the private file after copying it, then install the copy (#4619)
Topics: security shell-and-scripts
A root step that installs a file the typist names must copy it to a root-owned temp file in the target dir, run the checker on that copy, then rename it into place; checking the original leaves a window to swap it. The pinned wrapper hash in every steps file changes with each wrapper edit, so re-pin all six together (test: every file pins the wrapper at its own hash).
