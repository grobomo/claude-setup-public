# Lesson: a temporary change over a user's setting must save the old value and put it back (#3498)
Topics: workflow

A one-off re-pin overwrote the user's worker pin, and the later clear deleted it. The worker sat idle for 6 h 46 min. Before you change a setting the user asked for, read its current value. Make the tool restore it when the change ends, and log both the old and the new value.
