# Lesson: a send timeout must kill the process group, and detached tests must wait for their children (#1834)
Topics: shell-and-scripts testing

`subprocess.run(timeout=)` kills only the direct child. If the send command is a shell with a background `sleep`, the grandchild keeps the pipes open and `communicate()` hangs after the kill. Fix: `Popen(start_new_session=True)`, then `os.killpg` on timeout. Test it with a send script that starts a background `sleep` (the test hangs without the group kill).

A detached shipper outlives the test. If the test ends first, the child recreates the removed temp dir and the local-test runner reports "leaked temp item". Each detach test waits until the child's log has its line.

Check: `tools/run-mutation modules/restore/ship-backup "p.communicate(payload, timeout=timeout)" "p.communicate(payload)" -- python3 -I tests/restore/test_ship_backup.py Timeout` prints CAUGHT.
