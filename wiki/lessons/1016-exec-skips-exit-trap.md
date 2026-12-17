# Lesson: `exec CMD` after `trap ... EXIT` skips the trap, so the temp dir leaks (#1016)

Nine test suites did `T=$(mktemp -d); trap 'rm -rf "$T"' EXIT` and then `exec python3 - "$T" <<'PY'`. `exec` replaces the shell with python, so the shell never exits and its EXIT trap never runs: every run left a folder in /tmp. The trap looked right in review. Running the suite with `TMPDIR` set to a private empty dir showed the leftover in one step.

A second leak looked safe too: `XDG_RUNTIME_DIR=$(mktemp -d) systemd-analyze ...` (the form our own hook recommended). The folder name is never stored, so nothing can remove it: about 100 folders a day.

- Run the command plainly: `python3 - "$T" <<'PY'` as the last line still ends the script with python's exit code, and the trap runs.
- Store every temp dir in a variable and name it in a trap; give a tool a subfolder of it (`XDG_RUNTIME_DIR=$T/xdg`).
- To find leakers: `TMPDIR=$(mktemp -d ~/.cache/x.XXXX) bash test.sh`, then list that dir.

Check: `bash tests/test_mktemp_dirs_cleaned.sh` fails on an inline `$(mktemp -d)`, a temp dir with no trap, or an `exec` after the trap.
