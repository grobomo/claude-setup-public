# Lesson: let a less trusted input into a security gate only if it can only REMOVE work, never add it (#1085)

The gsu batch (`approval-queue plan`) trusts only wiki/queue/N.steps on main. Phase (c) of #563 had to make it obey the app's swipe answers, which live in a state file the app writes. Reading that file as "the steps to run" would have made it a second source of sudo commands. Reading it only as "ids to leave out" keeps main the only source: the worst a forged file can do is drop a step, and the dropped step is named on the gsu screen ("Not run (denied in the app): step K"), so the user sees it at the typed "yes".

Two details made it safe: the id is N:K:SHA8 of the command (shared `step_id`), so an answer for an old version of a step skips nothing; and a card that ran with a step left out keeps its N.steps (it is not retired as "all passed").

Check: tests/test_approval_queue.sh 55-60; a mutant that ignores the denial fails 5 of them.
