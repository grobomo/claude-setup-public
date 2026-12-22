# Lesson: read a log of foreign output as lossy text, and mark a step done only when it succeeded (#2023)
Topics: shell-and-scripts deploy-and-services
<!-- Index: Lesson 2023: lossy log reads, mark done on success -->

Source: #2023, #1728.

- A tool that parses its own ASCII headers out of a log still must not decode the whole file as ASCII: step output is any text, one 0xe2 byte stopped `approval-queue after` twice.
- A watcher that records "done" before it knows the result can never retry. Count failures in the state file, retry a few passes, then raise one item.
- A summary line must handle every branch of what it summarises: a "(check was ok)" skip is normal, not "stopped at a check".
