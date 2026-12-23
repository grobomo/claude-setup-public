# Lesson: route every board write of a tool through one function behind the switch (#2250)
Topics: board-and-github workers

When a tool must stop writing the board, do not allow-list it. Give it one function: switch new = a hub call (here: clear the task hold, sync projects the column), old = the old board call. A blanket search-and-replace of the call text also rewrote the new function's own body into a recursion: grep the result. Changing a tool that a pending approval card pins also changes its hash: refresh the pin, the pin test (tests/test_queue_2148_steps.sh) tells you.
