# Lesson: a page change shows up first in tests that pin its exact JS string (#2796)
Topics: comms-app testing

The comms-app tests grep the served JS for exact text (WC6 pinned the `nm=...;c.dataset.w=` run). Adding one clause to that line broke WC6, so run the whole serve test after any JS edit and update the pin in the same change. Also: in a single-quoted `check '...'` string you cannot escape a single quote, so make helpers print JSON (double quotes) and compare against that.
