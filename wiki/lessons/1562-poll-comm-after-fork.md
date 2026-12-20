# Lesson: after starting a background process, poll for the state you need instead of a fixed sleep (#1562)
Topics: testing shell-and-scripts

A test started fake Claude processes with `cmd & A=$!; sleep 1` and then read `/proc/PID/comm`. Right after the fork, the child still shows the parent's name until its exec runs, so on a busy CI runner the hook saw no Claude and test 18d failed (seen on PR 1287).

- Fix: `wait_comm` polls the same `/proc/PID/comm` the hook reads, max 5 s, and returns as soon as it matches. It is faster on a quiet machine and safe on a slow one.
- Proof: under a busy loop on every CPU, 100 fork-and-read tries: 4 misses with no wait, 0 with the poll.
- Gotcha: `bash -c 'sleep 3'` execs `sleep` as its last command, so comm becomes `sleep`. Keep a second command (`sleep 3; true`) when the process name matters.
