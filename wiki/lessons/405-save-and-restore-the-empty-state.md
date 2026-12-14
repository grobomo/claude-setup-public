# Lesson: save-and-restore must also save "nothing", or the temporary value sticks (#405)

The secretary shows a hand-off line ("#370 reading your comment") and saves the task it interrupts, so `--resume` can put it back. When there was no task, nothing was saved, so `--resume` found no file and left the hand-off line up. #370 went Done, the line still named it, and the board had no Now card for the manager. The fix saves an empty task too, and resume always writes back what it saved (empty = clear the line).

An older test even asserted "empty task: no resume file", so the gap was written down as intended behaviour. Test the round trip (save, change, restore) from every start state, including empty.

Check: start empty, hand off, resume; the task line must be gone. Revert the fix and confirm the test fails.

Second half: the next hand-off then saved the stuck "#370 reading your comment" line as "the task to go back to", and every later resume put it back. It showed for 54 minutes (12:25 to 13:19 CST). Guard both sides: never save a temporary value as the real one.
