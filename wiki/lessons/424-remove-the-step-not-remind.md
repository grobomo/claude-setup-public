# Lesson: when a "remember to do X" rule fails twice, make X happen by itself (#424)

A Lesson already said "right after `gh workflow run`, register the run with `secretary watch-run`". It was missed again: deploy run 49385514717 failed and I learned 15 minutes later, while the user waited. A second reminder would fail the same way, because the moment to remember is in the middle of other work. The fix was to drop the step: every collect now lists the repo's `workflow_dispatch` runs itself, and `watch-run` only adds the card link.

Check: when you write or reread a "remember to" rule, ask whether a timer or hook that already runs could do it instead. If yes, build that and keep the rule only as the optional extra (here: linking the card).
