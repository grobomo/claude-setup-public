# Lesson: a retry loop needs a back-off keyed on its input, not only a cap on its output (#1745)
Topics: workers

The P0 split cap (#1593) counted cards written, so a split that wrote none never hit it and re-ran every minute (27 "found nothing" items for #1420). Fix: remember which Plan comment an empty split read, and retry only when that comment changes or 60 min pass. Queue one item per Plan comment.

Check: a cap on output does not bound a loop whose output is empty; ask what stops the loop when it produces nothing.
