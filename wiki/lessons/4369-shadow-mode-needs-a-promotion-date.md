# Lesson: a shadow-mode tool with no promotion date stays shadow forever (#4369)
Topics: workers testing

A reviewer built to "watch first" never acted: nothing owned the switch. Give a shadow mode a test that fails when it should be promoted, or an alarm on the wait it was meant to remove.
**Lesson:** measure the queue the tool is meant to empty (here: share of holds), not only the tool.
