# Lesson: to prove a script writes a file atomically, put a logging mv first on PATH and check its log for "-f X.tmp X" (#3786)
Topics: testing shell-and-scripts

A status file read by a polling loop must never be half-written; write X.tmp then `mv -f X.tmp X`. The end state alone cannot show how it got there, so the test puts a tiny `mv` on PATH that logs its args and then runs /usr/bin/mv. Background jobs inherit PATH, so the detached job's writes are logged too. Also check no X.tmp is left.
