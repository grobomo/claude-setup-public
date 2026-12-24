# Lesson: a DB row written before a start must treat "no pid yet" as its own state, not as "ended" (#2679)
Topics: router testing

split_start inserts the splits row (pid 0, autocommit) before it calls the start command, then writes the pid. If the router dies or raises an uncaught error in between, the row stays "running" with pid 0. split_check then asked alive(0), got False, and read the row as an ended run: it parsed a stale split-N.out and could write split-empty.json, so the Plan backed off with no run ever made.

Fix: a pid-0 running row is marked failed and retried; its .out is never read.

Check: any "insert then start then update" pattern needs a branch for the half-written row in the reader, and a test that inserts that row by hand.
