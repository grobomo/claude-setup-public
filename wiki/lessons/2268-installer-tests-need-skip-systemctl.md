# Lesson: give an installer a SKIP_SYSTEMCTL switch so a temp-HOME test can run it (#2268)
Topics: systemd
The installer copies files, then calls systemctl --user. A test in a temp HOME must not touch the real user manager, so a switch skips that step. Check the unit text with a grep for the sg wrap; a mutation that swaps sg for sh must fail the test.
