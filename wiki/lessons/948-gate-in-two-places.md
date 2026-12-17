# Lesson: a merge gate can live in more than one place

For #948 I made the model review advisory in `tools/self-merge-pr`, and the tests passed. But the sweep (`tools/route-merge-green-prs`) also held a PR when the auto-review comment carried `<!-- manager: changes -->`, so nothing would have merged.

- Before relaxing a gate, grep every caller for the same signal (here the "changes" flag), not only the gate's own code.
- Keep the old behaviour behind a switch (`REVIEW_GATE=block`) so the old tests still pin it.
