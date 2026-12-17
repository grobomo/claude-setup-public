# Lesson: measure the gap between two buttons with one formula that works whether they share a row or not (#957)

The comment menu wraps: on a phone Delete may sit beside Edit or on the next row, and that changes with font size. A test that only checks `delete.left - edit.right` passes or fails by accident when the row wraps.

- Gap between two boxes a and b (from `getBoundingClientRect()`): `max(b.left-a.right, a.left-b.right, b.top-a.bottom, a.top-b.bottom)`. It is the empty space on the side where they are apart; it is negative when they overlap.
- Check the number against the rule (#724: 8 px between navigation and a change control), not by eye: the UX walk read "42 px" off a picture for a Close button whose CSS already said `min-height:44px`.
- Set gaps in `em` from the element's own font (17 px body here: `.6em` = 10.2 px), and let the test, not the arithmetic, be the proof.

Check: `grep -n "#957" modules/comms-app/tests/take-screenshots.py` shows both measurements.
