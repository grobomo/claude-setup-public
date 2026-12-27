# Lesson: pick a failure line only from the run's own lines, not quotes or info echoes (#3502)
Topics: planner
A journal tail can hold quoted ">" text and "filled NAME" echoes that match a failure regex ("FAIL", "failing"). Drop them before matching, and add "time limit" to the regex.
