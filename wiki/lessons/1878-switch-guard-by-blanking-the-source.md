# Lesson: guard a cut-over by emptying the input, not by adding a branch (#1878)
Topics: testing shell-and-scripts
<!-- Index: Lesson: guard a cut-over by emptying the input (#1878) -->

The wake script builds its reply line from `secretary status`. Under replies `new`, setting `SEC=""` makes the existing code see an empty status, so no reply line is built and the review and flow lines still work. That is a one-line guard with no new branch to keep byte-identical for `old`. A test that reads a tmux pane must respawn the pane per case (`respawn-pane -k`, `clear-history`), or an earlier case's text makes a "no line" check fail. The switch file is at `$CUTOVER_STATE/cutover/PAIR`, not `$CUTOVER_STATE/PAIR`.

Check: `bash tests/test_wake_replies_cutover.sh`; mutate `is-new replies` and it fails.
