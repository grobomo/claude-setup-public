# Lesson: `pkill -f PATTERN` can kill the shell that runs it (#1411)
Topics: shell-and-scripts

On 2026-12-18 the manager ran one Bash call with `pkill -f handoff-files/train-wait.sh; ...; pgrep -fc train-wait.sh`. That text was also in the calling shell's own command line (`bash -c "..."`), so pkill killed the shell too: exit 144, and the checks after it never ran.

- Anchor the pattern to the start of the target's command line: `pkill -f '^/bin/bash /path/train-wait.sh'`. The calling shell's line starts with `bash -c`, so it no longer matches.
- The `[t]` bracket trick is not enough when the plain target text appears anywhere else in the same command (it did here, in the `pgrep` after it). Tested: it still killed the shell.
- Better still: stop by unit (`systemctl --user stop UNIT`) or by a pid list from `pgrep`.

Check: `bash -c "sleep 999 & sleep 0.2; pkill -f '^sleep 999'; echo alive"` prints "alive" and leaves no `sleep 999`.
