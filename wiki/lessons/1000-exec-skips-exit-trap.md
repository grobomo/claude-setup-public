# Lesson: `exec` in a shell script skips its EXIT trap, so temp dirs leak (#1000)

`exec python3 ...` replaces the shell, so `trap 'rm -rf "$T"' EXIT` never runs and each test run left a temp dir. Drop `exec`; under `set -e` the last command's status is the script's status anyway.

Check: run the script with `TMPDIR` set to an empty dir and assert it is still empty (`tests/test_no_temp_leak.sh`). Putting `exec` back makes that check fail.
