# Lesson: wire a report-only check into the tick through step() and a temp file of the data the tick already has (#1680)
Topics: workers testing

The check tool (#1427) read the board itself, so wiring it in would have cost a second gh call per tick. The router writes the cards it already fetched to a temp file and passes `--cards FILE`. Wrapped in step(), a failing check is logged as "step failed" and the tick goes on. Gotcha: the tool reads STATE_DIR/ROUTE_DB, the router uses XDG_STATE_HOME; the step sets both with setdefault so they agree.

Check: tests/test_route_assignment_check.sh runs two full ticks on a fake board; the counter goes ticks=1, ticks=2. Removing the step makes it fail.
