# Lesson: test the logic of a browser check offline before CI (#518)

The worker box has no Chrome or Playwright, and a CI screenshot run takes 7-20 minutes. Before pushing the grid checks I loaded `serve-comms-app.py` in Python, set `SCHED_CMD` to the sample jobs from `take-screenshots.sh`, and called `schedule_page(query, now=...)` directly. That proved in seconds what the browser steps assume: the first non-empty cell links to the finer view, a failed job shows the word FAILED and the `bad` class in every grid view, and "later" then "earlier" gives back the same text.

Rule: write the check, then replay its assumptions against the rendered HTML. CI then tests the browser parts only (layout width, colour, clicks).

Gotcha: a check that must see a red cell needs sample data that makes one. The sample had a failed job, but it was faster than the cell, so it went to the repeats strip, not a cell. A failed weekly job lands in a day cell.
