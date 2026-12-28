# Lesson: read a file from the folder of the program that writes it (#3739)
Topics: runner

The planner writes planner-ticks.jsonl in its own state folder, not in the feed's STATE_DIR. A test that writes both files into one folder hides the mismatch: give each its own temp folder.
