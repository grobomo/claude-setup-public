# Lesson: mutate the failure branch, not the guard's first line (#1984)
Topics: testing

A mutation that skipped the "env not set" early return was not caught: tests always set it. Mutate the branch the test really drives (the hub unreachable line). Check with tools/run-mutation that it says CAUGHT.
