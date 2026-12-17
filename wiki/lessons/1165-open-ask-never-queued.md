# Lesson: a sweep that moves cards must treat every open ask as "someone is waiting", not only the newest marker kind (#1165)

Old asks (before #582) have no ask-kind marker, so "no approval marker" did not mean "no ask". Test the old-data case, not only the new format.
