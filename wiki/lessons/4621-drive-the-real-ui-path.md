# Lesson: a browser test must reach the state through the real buttons, not by calling the app's functions (#4621)
Topics: testing comms-app

The first version of the chat-over-sheet check (#4521) called `lockPage('sheet')` by hand. That proved the lock counter works, not that a real sheet plus "Chat about this" keeps the page locked. Clicking a case, Summarize, Chat about this, `_` and the sheet's close button tests what the user does. Also: functions inside the app's inline script (for example `closeSheet`) are not global, so `page.evaluate("closeSheet()")` throws; use the button (`#close`).
