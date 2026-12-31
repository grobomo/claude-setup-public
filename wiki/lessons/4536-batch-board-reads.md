# Lesson: read the board once per process, not once per card (#4536)
Topics: testing

A per-card gh call grows with the log, not the window. Batch (one list call), limit to cards in the window, and keep "unknown" on failure. Test with a slow stub gh under timeout.
