# Lesson: a new side effect on a shared code path needs an off switch in every test that reaches it (#3423)
Topics: testing workers

The split kick in tools/route-cards-to-workers starts the real planner (planner-run -> systemd-run). Seventeen router tests reach split_empty with idle workers and fake the secretary but not the planner, so the new call would have launched a real unit from a test run and replaced the p0 item those tests check.

Rule: before adding a call to a real program on a path many tests share, grep the tests that reach it (`grep -l SCRIPT tests/*`), and either give the call a fake-able env var plus an off switch those tests set (here `ROUTE_SPLIT_KICK=off`), or make the default inert. Test the new behaviour in its own file, calling the function directly, so the old tests keep asserting the old behaviour.
