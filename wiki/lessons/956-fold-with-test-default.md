# Lesson: when a default changes to "folded", give the old browser checks the old state instead of editing 30 of them (#956)

Folding the status lines made every older check that clicks Stop all, P0 or the alarm chip fail on a hidden element. The suite wraps `browser.new_context` once so legacy contexts start with the state saved as open, and the new test opts out with `plain=True`.

Check: in take-screenshots.py, `status_row` runs with `plain=True` and asserts the folded default.
