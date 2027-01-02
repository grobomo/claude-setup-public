# Lesson: a guard that greps one call shape passes while blind to the rest (#5102)
Topics: board-and-github

The #1207 tag test matched shell "gh pr comment" only, so Python gh("pr", "comment") calls went unchecked and the count line still said 0 bad. When you add a guard, list every way the thing can be called (shell, Python list args, subprocess) and test that each is found. Show the count, and mutate to prove it.
