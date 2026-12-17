# Lesson: when a switch changes from off to on by default, test "unset", "empty" and an explicit off separately (#1104)

Unset and empty look the same in a shell but not in `os.environ`: `"X" not in environ` is the default, `X=` is an explicit choice. Keep a named way to turn it off (ROUTE_EFFORT=off) and one test for each case (tests/test_route_effort.sh E1, E1b, E2).
