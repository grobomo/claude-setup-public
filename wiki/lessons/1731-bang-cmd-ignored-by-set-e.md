# Lesson: under `bash -e`, a failing `! cmd` stops the script only when it is the last command; use `if cmd; then exit 1; fi` (#1731)
Topics: testing shell-and-scripts

Card #1731 asked for a CI step with `! grep -q "SKIP part B" out.txt` followed by `grep -q "ok   B" out.txt`. The GNU bash manual lists, among the cases where `-e` does not exit, a command whose "return status is being inverted with `!`". So when the skip line was found, the step went on to the next grep, and a partial Part B (one "ok   B" line plus a failure) gave a green job. A local harness proved it: the card's step gave rc 0 on a fake partial failure, and the `if grep -q ...; then exit 1; fi` form gave rc 1. As the last line of a step, `! cmd` still works, because the last command's status is the step's exit code; that is why test-modules.yml (firewall job, `! grep -q '^SKIP' fw.log`) is fine. Lesson 1129's advice holds only in that last-line spot.

Check: `bash -e -c '! true; echo still-running'` prints "still-running" with rc 0. In a run block, write the skip check as an `if`, or put it last.

Source: https://www.gnu.org/software/bash/manual/html_node/The-Set-Builtin.html (the `-e` option, list of exceptions).
