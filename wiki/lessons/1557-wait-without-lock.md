# Lesson: wait for CI outside the lock, then rerun the whole call (#1557)
Topics: shell-and-scripts testing

Looping inside a locked section starves other mergers (#1363). Put the wait between two complete tries, so each try takes the lock only for check-and-merge and every guard runs again for free. Test the lock by probing it from inside the fake gh during the wait.
