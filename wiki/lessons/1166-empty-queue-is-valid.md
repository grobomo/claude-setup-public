# Lesson: a check over a set of files must pass when the set is empty (#1166)

`tests/test_steps_tool_names.sh` failed when no `wiki/queue/*.steps` file existed. That broke the first automatic retire PR (PR 899), which removed the last step file. Empty was a normal state, not a bug.

Check: run the test against an empty fixture on purpose (`D=<empty git repo> bash tests/test_steps_tool_names.sh` exits 0).
