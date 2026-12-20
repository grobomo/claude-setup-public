# Lesson: split a root setup script from its daemon so tests need no root hooks (#1386)

Topics: security

A root script that must ignore env hooks cannot be tested as non-root beyond its refusals. Put the logic worth testing (the socket daemon) in a separate non-root program with its paths as arguments, and test that on a temp socket. Test the root script only for refusals, and give it a `--check` that any user can run on the real host (it fails if the caller can `cat` the key).

Check: mutations (umask 000, symlink check removed) fail tests in `test_cloud_cert_helper.sh`.

**Lesson (#1386 fix):** a non-root daemon cannot chown a socket to a group it is not in (EPERM). Let systemd own it: a .socket unit with SocketUser/SocketGroup/SocketMode, and the daemon takes fd 3 (LISTEN_FDS=1, LISTEN_PID = its pid). Test with a group the test user is not in, not its own.
