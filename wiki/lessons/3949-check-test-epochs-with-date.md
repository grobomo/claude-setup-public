# Lesson: compute a test's fixed timestamp with `date -d @N` in the target zone, never by mental arithmetic (#3949)
Topics: testing comms-app

The pin chip test wrote an epoch and expected "09:40" Central; the code printed "21:40" and was right. `TZ=America/Chicago date -d @1798515600` showed the truth in one second. Put the human-readable time in a comment next to the number, checked with that command.
