# Lesson: a "no duplicate" test must reach the line it guards, or a mutation will pass (#1057)

The first dedupe test for the walker inbox ("a 2nd deploy-check adds none") passed even with the dedupe grep broken. The closed walk card had been promoted to "last walk", so the 2nd run saw 0 changed lines and exited before the enqueue. The mutation check (`tools/run-mutation`) showed NOT CAUGHT. Fix: keep a card open in that step so the run reaches the enqueue.

Also: giving an exit code a meaning (3 = skipped: RAM) breaks fakes that used it as "failure"; grep the tests for the old use.

Check: after writing a test for a guard, break the guard in a temp copy; if the test stays green, it never reached the guard.
