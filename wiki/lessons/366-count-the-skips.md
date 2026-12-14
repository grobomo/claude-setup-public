# Lesson: count how often a "next run" skip happens; it may never run (router fix starvation)

Five worker PRs sat CONFLICTING for hours. The router log had 846 lines "PR needs a fix; worker busy, next run" and only 29 fix runs. Each tick checks routes first, then hands free workers new cards. A worker that finishes in that tick is still "busy" when its PR is checked, then gets a new card before the fix is tried again. "Next run" never came while the queue had cards.

Fix: remember a fix skipped as busy; a free worker runs that fix before it gets a new card. Test G22 reproduces the same-tick case.

Check: for any "will retry next run" message, `grep -c` it against the count of the action it defers. A large ratio means starvation, not patience.
