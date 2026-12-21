# Lesson: count the `..` from the test file when a test calls a repo tool (#1859)
Topics: testing

`HERE` in this test is the module dir, so `tools/` is three levels up, not two. The wrong path made the switch read as old and the new-behavior cases failed. Also, assert "nothing typed" by comparing the tmux pane before and after, not by grepping for text earlier cases left in it.
