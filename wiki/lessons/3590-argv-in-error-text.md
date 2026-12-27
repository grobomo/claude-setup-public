# Lesson: a subprocess error prints its whole argv, so cut it before a fact keeps the line (#3590)
Topics: planner

Python's TimeoutExpired and CalledProcessError text is "Command '[ARGV]' timed out after N seconds" or "... returned non-zero exit status N.". When the argv holds a prompt, a 200-character cut keeps only the prompt and loses the part that says what happened. Cut the list with a regex that looks ahead for the tail, then cut the length (collect-planner-feeds, ARGV_RE).
