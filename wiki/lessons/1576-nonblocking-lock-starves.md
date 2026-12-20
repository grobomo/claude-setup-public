# Lesson: a non-blocking lock in a low-rate job starves under a busy peer (#1576)
Topics: deploy-and-services shell-and-scripts

deploy-main runs every 5 min and took the shared merge lock with `flock -n` (#1462). With merges back to back, every tick found the lock busy and skipped, so a merged P0 fix sat undeployed (#1420). A job that runs rarely loses every race against a peer that runs often.

- Wait a bounded time instead (`flock -w 120`, below the timer period), so the job gets the lock in the gap between two merges.
- Count consecutive skips in state and alarm on the 3rd, so starvation is seen instead of logged quietly.
- Test both sides: a holder that lets go inside the wait (background `flock FILE sleep 2`) and one that holds past it.
