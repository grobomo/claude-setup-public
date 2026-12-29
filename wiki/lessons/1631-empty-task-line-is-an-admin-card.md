# Lesson: a task line that is cleared empties the Now column, so name an admin card instead (#1631)
Topics: board

Now is built from fresh task lines (`board sync-now`), so a restart that clears the line made the manager card vanish. Admin work (restart, merges, alerts) now sets the line to a daily admin card; `board ensure` already finds a card by exact title, so no new lookup code was needed. When a view is derived from a state, give the "nothing" state a real object, not an empty value. Tests that call a script which writes the real task line must inject a fake (DOING_CMD).
