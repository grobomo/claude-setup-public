# Lesson: test a remote install by putting a fake ssh first on PATH (#3563)
Topics: shell-and-scripts testing

A fake `ssh` that logs argv and stdin, drops the options and host, and runs the rest with HOME set to a temp dir proves the whole remote effect (file lines, modes, idempotence) with no server. Send the remote script on stdin (`sh -s`), with only validated values in it (key type, base64 blob, path regex): no quoting trouble, no injection.

Check: `bash tests/deadman/test_install_deadman_ping_key.sh`; a mutation that drops the already-present check fails "second run added a copy".
