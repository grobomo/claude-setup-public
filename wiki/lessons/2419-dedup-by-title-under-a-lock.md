# Lesson: a filer that dedups by its own ids files twins when the id changes; dedup on the title too, under a lock (#2419)
Topics: workers board-and-github

- What happened: on 2026-12-22 cards #2196 and #2200 repeated #2189 and #2195 about 75 s later, same title and body. tools/file-standing-card skips by entry id ("backlog:<id>" in its state) and the board twin check (#1641) needs a shared file path in both bodies, so a planner entry that came back under a new id, with no path in its plan, passed both.
- Rule: a tool that files cards also records the exact title it filed (with the card number) and skips a title whose card is still open or was filed within the last hour (the open list can lag). Hold one flock over read-state, file, save-state so two overlapping runs cannot both read the old state.
- Check: tests/test_file_standing_card.sh D1-D4 (twice in a row, and two runs at once, give one card).
