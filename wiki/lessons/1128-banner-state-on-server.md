# Lesson: with no node here, put "what is new" logic in Python so tests can run it (#1128)

The page JS cannot run in tests (no node). Keep the decision (first load shows nothing, only items after `since`) in the server reply, and keep the JS to display and a 5 s timer, checked as text. A poll that reads only the cache and refreshes in a background thread never makes the phone wait for GitHub (#1122).
