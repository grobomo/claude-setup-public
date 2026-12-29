# Lesson: a "this will happen on its own" shortcut must check that it can happen now, not list the reasons it cannot (#4078)
Topics: workers board-and-github

The router's #1584 branch skipped the fix-cap alert for an approved PR because "it merges". It listed reasons it might not merge (red CI #2656, newer send-back #3980) one bug at a time. A merge conflict was not on the list, so PR 3555 sat approved and conflicting for about 4 h with no item, and the sweep logged "its worker rebases it" 107 times (RCA 0043).

Check: for any branch that skips an alert or a run because something "will happen anyway", write the condition as "can it happen now" (mergeable, green, no send-back) and add a test where it cannot.
