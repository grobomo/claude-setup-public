# Lesson: split a root setup script from its daemon so tests need no root hooks (#1386)

Topics: security

A root script that must ignore env hooks cannot be tested as non-root beyond its refusals. Put the logic worth testing (the socket daemon) in a separate non-root program with its paths as arguments, and test that on a temp socket. Test the root script only for refusals, and give it a `--check` that any user can run on the real host (it fails if the caller can `cat` the key).

Check: mutations (umask 000, symlink check removed) fail tests in `test_cloud_cert_helper.sh`.
