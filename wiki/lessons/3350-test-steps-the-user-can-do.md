# Lesson: a Verify test step must be one the user can do on the phone (#3350)
Topics: board-and-github workers

The test for #3350 asked the user to look at a "Planner 24h" line in session facts. The user asked: "Where would I see session facts? Or is this not meant for me to test". Session facts, my context and files on the server are not on the phone.

- If the check needs the server, run it myself, keep the output (tools/keep-output), quote it, and ask "Tap ok if my own check counts as the test".
- A step for the user names only what the phone shows: a GitHub page, the comms app, a notification.

Check: before `board verify N --test FILE`, read FILE and ask of each step: can the user do this with only the phone?
