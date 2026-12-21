# Lesson: a killed run needs a save step by the parent, and timeout(1) exits 137 after a KILL (#1782)
Topics: workers shell-and-scripts

- timeout(1) returns 124 on TERM, but 137 when it had to KILL after the -k grace. Judge a timeout by elapsed time against the limit, not only by rc.
- Output written only at the end (json) is lost on a kill. The parent must save the work (commit and push) after the child dies.
- Test it: fake a run aged past the limit, check the save call and the note, then drop the save call and watch the test fail.
