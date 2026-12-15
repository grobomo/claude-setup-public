# Lesson: re-read main for newer results before writing docs (#496)

My first run of #496 wrote the howto from the spike-1 result ("one tap covered 2 jobs; the chained case is still being checked"). Spike 2 had already landed on main as decision 0066: a job that starts after the tap asks again, so the batch is one looping job. The howto was stale on arrival.

- A doc that states "still being checked" can be wrong by the time it merges. Before writing it, `git fetch` and grep main for the topic (here: `spike`, decisions list).
- Rule: link the newest decision record instead of copying a result that may change.
- Check: `grep -rn "still being checked" wiki/` finds nothing, and the howto links the decision that holds the result.
