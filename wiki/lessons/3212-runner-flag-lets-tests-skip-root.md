# Lesson: a --runner flag lets a root-only sandbox path be tested without root (#3212)
Topics: testing security

The weekly replay needs root (systemd-run with DynamicUser). Tests cannot. So the runner is a flag: `fork` (default, tests) and `systemd-run` (the unit). The argv for the sandbox is a pure function, so a test can read it. The unit lists the same -p properties in comments, and a test greps the plan, unit and script so the three cannot drift.

Check: `bash tests/test_replay_heldout_units.sh`.
