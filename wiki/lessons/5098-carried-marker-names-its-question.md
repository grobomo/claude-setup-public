# Lesson: a marker carried onto a new comment must say which question it answers (#5098)
Topics: board-and-github comms-app

board qa-note keeps the ok|problem buttons shown by copying the card's open ask marker onto each status note (#688). The note itself asked nothing, so the user saw buttons with no question (#1199). The fix adds one line before the copied marker: "Still open: FIRST LINE, DATE, LINK" of the comment that really asked.

Rule of thumb: whenever code copies UI state (a button, a marker) from one message to another, copy the context that makes it readable too. A test should read back the posted text, not just the exit code.

Gotcha: a fake gh shared by the board and the secretary must answer by argument pattern; the board's `--jq ... @json` call wants one JSON object per line, the secretary's raw call wants a JSON array.
