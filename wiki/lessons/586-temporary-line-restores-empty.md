# Lesson: a temporary status that "restores the old one" restores nothing when there was none (#586)

The secretary already put "#N reading your comment" on the task line when it handed over an item (#132), and put the interrupted task back at `done`. With no task line before the item, `done` restored an empty line, while the work on issue N often went on for hours. The board then showed no manager card (#583). The hand-off looked like it solved the problem in every test, because every test set a task line first.

Fix: when there is nothing to restore, the hand-off becomes the real task ("#N issue title") instead of a temporary line. A line that already names N is left alone; a line for another card keeps the old save-and-restore.

Pattern: for any "show X for now, then put back Y" feature, test the case where Y is empty. Ask what the user should see after the temporary state ends, not only during it.

Check: `bash tests/test_secretary.sh` checks 28e-28h (empty line before `next`, then `done`).
