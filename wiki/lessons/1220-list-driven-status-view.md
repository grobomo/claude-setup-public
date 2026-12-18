# Lesson: drive a status page from a list and show "no data" instead of hiding rows (#1220)

Build the view from one list (AGENTS) so a new item is one entry, not a page change. Wrap every file read so a bad or missing journal gives a "no data" row: a hidden row looks like a healthy system. Test with fake files for each state (ok, stuck, missing, corrupt, old).
