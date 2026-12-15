# Lesson: `grep -c` on a missing file prints nothing, not 0 (#481)

My test helper `alerts() { grep -c "ALERT" "$LOG" 2>/dev/null || true; }` counted alert lines in a log that a quiet run never creates. With no file, grep writes its error to stderr (hidden), prints no count and exits 2; `|| true` hides the exit code, so the helper returned an empty string. The checks `[ "$(alerts)" = 0 ]` then failed on exactly the "quiet" cases they were meant to prove.

Fix: test the file first: `if [ -f "$LOG" ]; then grep -c ALERT "$LOG"; else echo 0; fi`. (A pipe, `cat "$LOG" 2>/dev/null | grep -c ALERT`, also prints 0, but shellcheck flags it as SC2002.)

Check: run the counter against a path that does not exist; it must print `0`, not an empty line.
