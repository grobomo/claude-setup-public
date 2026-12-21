# Lesson: in the wake-script tests, check the script's own output, not a count of lines in the tmux pane (#1871)
Topics: testing workers

My first new test counted "Review queue" lines in `tmux capture-pane` before and after a run. It failed on a correct script: the visible pane is a fixed screen, so after enough typed lines the count stops changing. The script prints "woke Claude: TEXT" itself, so the test greps that output instead (and the idle flag for the no-wake case).

Check: a new wake test fails when you mutate the guard (`tools/run-mutation`), and does not depend on how many lines the pane already shows.
