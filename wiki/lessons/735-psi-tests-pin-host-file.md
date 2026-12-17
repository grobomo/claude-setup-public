# Lesson: a rule that reads a /proc file needs a test hook, and every old test must pin it to a fake (#735)

Adding the CPU PSI rule to `shadow_tick` made it read `/proc/pressure/cpu` of whatever host runs the tests. On this server "some" avg300 is about 55-65%, so the older tests that expect an allowed start would pass or fail by machine load, not by code.

- Give the reader a path hook (here `PSI_CPU` in the env dict), like `PSI_MEMORY` and `CGROUP_ROOT` before it.
- Point the shared test env at a missing file, so old tests keep their old meaning (rule skipped), and only the new tests feed a fake file.
- Check: run the suite on a busy host; results must not change.
