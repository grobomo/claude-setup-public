# Lesson: a new import in the router breaks tests that copy it to a temp tree (#1326)

QO4 copies the router plus a fixed list of helper modules into a temp dir. A new `import` in tools/route-cards-to-workers (here flag_retry, which itself needs atomic_write) fails there with ModuleNotFoundError until the copy list gains it.

- When you add an import to the router, grep tests for `worker_card.py` and add the module and its own imports.
- Run the whole suite, not only the new tests: the break was in an unrelated test.

Topics: workers testing
