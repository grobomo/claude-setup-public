# Lesson: board verify on your task-line card ends the task line; set the next one first (#1728)
Topics: shell-and-scripts board-and-github
<!-- Index: Lesson: board verify ends the task line (#1728) -->

On 2026-12-22 the manager closed five manager-step cards in a row. After each `tools/board verify N`, the next Bash call was refused by the task-line hook ("#571: no task line"): the card had left Now, so its line no longer counted. Putting `tools/doing` in the same command does not help, because the hook checks the whole command before it runs.

Check: run `tools/doing "#M phrase"` as its own call before working on card M, and again after each verify. For a run of reviews, a line on the P0 card (`#1728 ...`) stays valid while the P0 is in Now.
