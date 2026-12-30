# Lesson: a gate must read the queue its writers use, not only the posted result (#4339)
Topics: workers testing

If every message goes through an outbox, a gate that reads only what was posted is blind for the delay. Read the unsent rows too, and test with the relay stopped. Also: a test that overwrites a shared fake (view.json) must keep its other fields.
