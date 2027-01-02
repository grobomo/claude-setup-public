# Lesson: share private data by dropping flagged rows, not redacting them (#4934)
Topics: board-and-github security

- A row with one leaked value is still a leak after a partial scrub: drop it and count the drops in a MANIFEST.
- Reuse the scanner that guards the wiki (tools/scan-for-private-data.py) so one deny-list rules both.
- Gotcha: the scanner allows .test and .example emails, so a test needs a real-looking address to prove a drop.
