# Lesson: a monitor that reads /proc needs its tests to fake /proc (#4074)
Topics: workers shell-and-scripts

Adding a scan of the real /proc to the disk alarm made old tests fail
only on a host that had deleted-but-open files: the alarm line gained
text the tests did not expect. **Lesson:** give every system-reading
feature an env override (PROC_ROOT) and point all tests at an empty
fake tree, not just the new test. Check: run the old tests on a busy host.
