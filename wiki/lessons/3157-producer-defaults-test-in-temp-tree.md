# Lesson: test a path-relative default by copying the script into a temp tree with fake tools (#3157)
Topics: pain testing

The producer finds its default tool from its own file path, so a test copies it to a temp tree (modules/pain/producers + tools/) with fake tools: the real board and hub are never touched, and "tool missing" is just a rename. Source: #3140, #3157.
