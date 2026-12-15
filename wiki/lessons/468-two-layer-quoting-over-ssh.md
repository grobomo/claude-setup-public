# Lesson: `ssh host sudo runuser -c STR` has two quote layers (#468)

ssh joins its arguments with spaces and the remote login shell parses them again. `runuser -c` then takes ONE string that a second shell parses. A command with spaces, quotes or `$(...)` must be single-quoted twice: each argument for the inner string, the whole inner string for ssh.

- Build it with one helper (`sq`: wrap in `'...'`, turn each `'` into `'\''`), not by hand.
- Test with a fake ssh that runs the string through `sh -c`, like the real remote. Feed it `a b`, `it's`, `$(touch X)` and `;touch X`; assert the args arrive intact and X is not created. Dropping `sq` fails that test.
- Check: `bash tests/test_login_remote_worker.sh`.
