# Lesson: add no visible control the user did not ask for, and share one function for shared UI (#4776)
Topics: comms-app wiki-and-docs

A theme button spread from the wiki to every page through copy-and-extend cards, though the user only asked the wiki to follow a light/dark setting. Tests proved the button worked, not that anyone wanted it.
Check: quote the user's words in the card before adding a control; add a guard test that the control is absent once removed (test_page_header.py).
