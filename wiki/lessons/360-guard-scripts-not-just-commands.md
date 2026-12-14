# Lesson: a hook that checks typed commands cannot see commands inside scripts (#360)

The hook block-user-systemd-verify.py stops `systemd-analyze --user verify` typed in a Bash call. A test script (test_comms_app_memory.sh U6) ran the same command from inside a file, so the hook never saw it. It replaced the live user bus socket and `systemctl --user` broke (lesson 41, 3rd+ time).

A guard on one entry point leaves the others open. Add a repo-wide test that scans the files too (tests/test_no_unsafe_user_verify.sh), and make the safe form the only form: `XDG_RUNTIME_DIR=$(mktemp -d)` on the same line.

Check: undo the fix in a copy and run the scan on it. It must exit 1 and name the file and line.
