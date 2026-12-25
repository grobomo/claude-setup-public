# Lesson: a hook that reacts to a marker must ask whether the marker is new, or a repeat of an old one starts the clock again (#2825)
Topics: board-and-github testing

- Wrong: `board_after_ask` ran `board verify` on every say with the ok|problem marker. `board qa-note` copies the open ask's marker into each 24 h status note, so every note set a new 48 h due and the QA watch never ended.
- Rule: before an action that resets state (a due, a timer), check whether that state already exists. Here: a card with a QA watch row skips verify; only a card without one gets a due.
- Check: tests/test_qa_note_keeps_due.sh drives real board qa-note through the real secretary.
