# Lesson: `secretary done N TEXT` on a local chat item posts nothing, so it is refused (#3393)
Topics: secretary
<!-- Index: Chat done posts nothing || done N TEXT on a local chat item is refused with a say hint -->

- Wrong: a local chat item has issue 0, so `done N TEXT` stored the text as a note and queued nothing for GitHub. The reply looked sent and never was.
- Rule: `close()` in tools/secretary dies with exit 2 and names `secretary say #N TEXT` (N from the item title). `done N` with no text, `defer`, and the p0 branch (which posts on its card) are unchanged.
