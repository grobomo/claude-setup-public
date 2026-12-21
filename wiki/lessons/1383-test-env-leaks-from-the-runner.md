# Lesson: a test that starts a script must neutralise every host process the script checks (#1383)
Topics: testing shell-and-scripts
<!-- Index: Lesson: neutralise host processes a tested script checks (#1383) -->

start-claude-work.sh stops when a package manager runs (`pgrep -x dnf|apt|rpm...`) and when another Claude runs. The test faked these only in the one check that tests them, so a real apt or rpm on a CI runner stopped every start. `env -i` calls dropped even a global fake.

- Export a fake of every host-dependent input once at the top of the test (here `BUSY_PATTERN`), and pass it through each `env -i` call.
- After `kill PID` of a fake process, wait until it is gone (`killwait`), or the next check still sees it.
- Proof: with a fake `apt` process alive, the old test failed 4 checks (E1-E4) and the new one passes 60; without the export, the mutant fails.
