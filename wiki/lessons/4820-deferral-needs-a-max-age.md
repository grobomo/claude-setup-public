# Lesson: a gate that defers work needs a maximum wait and a signal (#4820)
Topics: workers testing

A load gate that only says "not now" can say it forever under sustained load. Store the first deferral time, cap it, and raise a pain when the cap fires. Gotcha: the router's STATE is not the test's STATE_DIR; read env("STATE_DIR", STATE) or a test writes into the real state dir.
