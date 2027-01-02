# Lesson: when two refresh loops fill one container, each must clear only its own children (#4866)
Topics: comms-app testing

The chat's sticky-note row (#3733) was refreshed every 15 s by `notesLoad()`, which set `textContent=""` on the whole row. Adding routed-request notes to the same row from a second loop (`rqLoad()`) would have made them flicker away on every note refresh. Fix: each loop removes only the buttons it owns (a `req` class marks request notes), and the row's hidden state counts both sources.

Check: grep the JS for `textContent=""` on any container another function also appends to.
