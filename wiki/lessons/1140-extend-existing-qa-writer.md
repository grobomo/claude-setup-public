# Lesson: grep the tools for the card's idea before building it (#1140)

Card D asked for a new `board qa-note-auto`, but tools/write-qa-notes (#1076) already wrote the note. Grep "qa-note" first; extend the existing writer with the missing data (deploy time, journal errors, reactions, bugs) instead of adding a second one. Keep a note's line count fixed (fold per-unit data into one line) so "under 10 lines" holds for any input.
