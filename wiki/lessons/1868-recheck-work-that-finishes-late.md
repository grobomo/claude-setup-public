# Lesson: a one-shot check after an async step loses work; park it and re-check each tick (#1868)
Topics: board-and-github shell-and-scripts

The merge sweep looked for the auto-review file once, right after the merge. The review is written in the background and landed 6 s later, so the PR was marked done with no card. Fix: if the result is not there yet, keep the item in a pending list and re-check it each tick, with a timeout and one alert. Never mark "done" on "not found yet". Gotcha: a test that only covers the late case needs a mutation (mark done on no-file) to prove it bites.
