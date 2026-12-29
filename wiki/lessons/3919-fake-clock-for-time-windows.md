# Lesson: a time-window test needs two events far apart on a fake clock, or a mutation that drops one event still passes (#3919)
Topics: testing

The first archive test acked right after the answer, so "archive from the ack" and "archive from the answer" gave the same result and the mutation that ignored the ack passed. Pinning `time.time` for the ack call to 48 h after the answer made the test tell them apart (mutation now FAILs).
