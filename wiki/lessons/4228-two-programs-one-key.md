# Lesson: when two programs share a value, print it explicitly; do not re-parse it from prose (#4228)
Topics: router planner

The feed read the draft key as "first word of the title" because tests used a key as the title. Put the value in the line (`[draft KEY]`) and test with a title that differs from the key.
