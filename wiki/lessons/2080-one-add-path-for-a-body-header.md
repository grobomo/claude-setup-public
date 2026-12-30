# Lesson: put a shared body header in `board add`, not in each caller (#2080)
Topics: board comms-app

The router split and a hand-made card both end in `tools/board add`, so one function there (`split_from_line`) keeps them from drifting. Gotcha: an older test's fake `gh` answered every `issue view` with labels, so the new parent-title lookup put labels into the body; give such a fake a branch for `title`. Check: `bash tests/test_board_split_from_line.sh`.
