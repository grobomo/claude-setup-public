# Lesson: measure token waste from session logs, one sign per check (#4008)
Topics: testing workers

Claude session logs carry usage per reply; the same reply id repeats per content block, so count each id once. Give each waste sign its own check and its own fixture, or the 3-card cap hides a dropped check and the mutation test passes by luck. Fixture files need an mtime inside the fake week (`touch -d @NOW`), or an "older than 7 days" filter drops everything.
