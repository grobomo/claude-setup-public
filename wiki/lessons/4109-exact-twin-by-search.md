# Lesson: an exact-duplicate check should ask the search API for the one title, not scan a fixed list window (#4109)
Topics: board-and-github testing

A list with `--limit 500` silently misses every card older than the window: the board had 835 open (wiki/rca/0040-tests-leak-to-real-board.md:27). A single `gh issue list --search 'in:title "T"'` reaches all open issues; then compare exactly on the rows it returns, since search matching is fuzzy. Strip the speaker tag the filer adds before comparing bodies, or the twin never matches.
