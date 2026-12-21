# Lesson: to prove a write-time switch check, draft before the switch flips and write after it (#1879)
Topics: testing

A check made "at write time" only matters for work that was started under one switch value and lands under another. A test that reads the switch, decides and writes in one step never puts work in flight, so a mutation that deletes the check still passes.

In scenario `cutover-replies` (second half) the new path first drafts replies for unanswered items, then the break-glass flips the switch to `old` and the old path answers, and only then are the drafts written with `replies_live.send_reply`. With the check, the drafts are skipped; without it, item c30 gets two replies and the scenario fails (`tools/run-mutation`, PR for #1879).

Gotcha found on the way: the scenario's `run` script exports `REPO=o/r` for the fake gh, which overwrote the repo path that `runnerlib` reads from `REPO`. Pass the path again on the driver's command line.
