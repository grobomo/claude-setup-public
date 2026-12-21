# Lesson: a retry spool needs a test where the drain fails, not only one where it succeeds (#1775)
Topics: testing

The first tests for the pain spool (#1775) covered "hub down, then back, the spool drains". A mutation that threw away the rest of the spool on the first failed send survived: every drain in the tests succeeded, so the "keep what was not sent" branch never ran. One more test (drain while the hub is still down, expect every entry kept in order) caught it.

Rule: for any queue or outbox, test the drain both ways: target up (entries leave once) and target down (entries stay, in order). Prove the second with a mutation that drops them.
