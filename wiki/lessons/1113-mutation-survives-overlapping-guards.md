# Lesson: two guards for one risk hide each other from tests, so test each alone (#1113)

The firewall script refuses when ssh is not allowed, and also rolls back if ssh is not open after the change. My first mutation (delete the first guard) still passed all tests, because the second guard caught the same case and the fake reload hid the difference. Only a test that triggers one guard alone, and checks its own message, catches a mutation of it.

Check: for each guard, run `tools/run-mutation` on it; if the tests stay green, add a test that makes only that guard fire and asserts its message.
