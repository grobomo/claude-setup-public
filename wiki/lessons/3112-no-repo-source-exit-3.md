# Lesson: before giving a producer a default source, grep the repo for who writes it; if nobody does, exit 3 with "no source: WHY", do not invent a path (#3112)
Topics: testing pain

- Of four producers, only unsaved-work had a real writer (handoff.md, claude-work.log in the state dir). verdict-invalid, unread-attachment and state-mismatch read data no repo file or command produces (hub /tasks needs socket and token).
- An invented default file would pass its own test and never exist live (#2316). Exit 3 plus one stderr line tells the clock job, and the reader, that the input is missing, not broken (exit 1).
