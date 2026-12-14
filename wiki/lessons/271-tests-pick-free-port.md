# Lesson: tests pick their own free port (#271)

The "run with `TEST_PORT=`" gotcha (#234 and later) is retired: `tests/lib/free_port.sh` asks the OS for a free port, so a port held by another worker no longer turns a run red. `TEST_PORT` still overrides. Check: hold 18089-18091 with dummy listeners and run the suite (463 pass); with the fixed port back it fails 149.
