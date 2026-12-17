# Lesson: a "retry once after refill" inside a loop needs a flag, and a test where the retry succeeds then the loop asks again (#1083)

The router asks the filer once per starved worker and stops at the first "nothing due". Adding "run the planner, then ask again" there looked safe because the loop breaks on "nothing due", but when the retry filed a card the next round hit "nothing due" and would have run the planner a second time. A `planned` flag keeps it to one planner call per run; the test that proves it uses a filer that answers nothing, filed, nothing (PL6), because the simple "always nothing due" fixture never reaches the second call. Also: set the fake planner command globally in router tests, or every old test starts the real planner.

Check: `bash tests/test_route_cards_to_workers.sh` (PL1 to PL6).
