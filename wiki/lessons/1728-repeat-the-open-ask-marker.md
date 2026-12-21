# Lesson: on an issue with an open question, a follow-up repeats the ask marker or waits (#1728)
Topics: board-and-github comms-app
<!-- Index: Lesson: on an issue with an open question, a follow-up repeats the ask marker (#1728) -->

#1728 had an open question (the Part 3 buttons). A follow-up comment without a marker was refused by `tools/secretary say`: "refused: would hide the open question ... close with `done ID` (no text), or repeat the ask marker". The reason, from the comment in `open_ask` (#177): "a Claude comment without a marker hides the app's buttons for an earlier ask".

So a follow-up on an issue that waits for the user either ends with the same `<!-- ask: ... -->` line (the buttons move down to it), or it waits until the user has answered. Text with `|` (every ask marker) has to go in a file with `say '#N' -F FILE`.

Check: before `say` on a Waiting on user card, look at its last ask marker and copy it as the last line of the new comment.
