# Lesson: a test stub hid a non-executable file (#1114)

The router ran the planner `.py` path directly. Git stored it as mode 100644, so the live call failed with `Permission denied`, while every test passed: they all set ROUTE_PLANNER_CMD to a stub, so the real command line never ran (#1083, #1114).

- Run scripts through their interpreter (`/usr/bin/python3 -I PATH`), like the systemd unit does; then the exec bit does not matter.
- Keep one test that runs the REAL default command (a dry run with temp state), not the override. Check it: break the default (direct path) and the test must fail with rc=126.
