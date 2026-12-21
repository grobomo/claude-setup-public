# Lesson: an outbox lookup that matches on text alone skips a legitimate post for another task (#1770)
Topics: workers testing

While building the idempotent outbox, the first lookup matched the plain text. A test with the same words for two tasks showed the second task would be treated as already posted. Fix: the posted body carries a hidden marker with the key (task id + step), and lookup matches the whole body.

Check: tests/runner/test_outbox.py test_key_separates_steps_and_tasks; mutation: a constant key fails 6 tests.
