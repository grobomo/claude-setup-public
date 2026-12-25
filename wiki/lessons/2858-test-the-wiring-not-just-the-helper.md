# Lesson: test the branch that wires a helper in, not only the helper (#2858)
Topics: testing

report_label had a test, but the `if scope == "user" and unit == REPORT_UNIT` branch in history() had none. Stub the I/O functions on the loaded module (journal, runs_of, gaps), call history() and assert who gets a label. Then mutate each condition: all three mutations were caught.
