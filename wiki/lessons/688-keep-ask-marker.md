# Lesson: a status note over an open ask must carry the ask's marker (#688)

`board qa-note` was refused on 31 of 44 cards (#686): the secretary refuses any comment that would hide an open `<!-- ask: ... -->` (it hides the buttons, #177). The fix lives in the tool that posts, not in each caller: qa_note now appends the open ask's own marker line to a temp copy of the note (never the user's file) and does not double a marker the file already has. `open_question` became `open_ask_body` (returns the text) so the board and the secretary use the same check (#491, #686).

Check: `bash tests/test_board.sh` (QN4-QN7).
