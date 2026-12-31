# Lesson: a test must never depend on the free disk of the host it runs on; fake the disk in setUp (#2102)
Topics: testing

Update 2026-12-22 (#2113): the restore suites read the free disk of the host they ran on, so they passed or failed with the machine, not the code. Once the disk was faked in setUp, a hidden schema test from migration 004 ran and failed: the real disk check had been masking it. Fake every host resource in setUp, then fix what the honest run shows.

Check: `grep -rn statvfs tests/` shows no test reading the real disk without a fake.
