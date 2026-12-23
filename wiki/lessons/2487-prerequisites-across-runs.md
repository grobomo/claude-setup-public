# Lesson: a prerequisite gate must accept the evidence wherever it lives, and the plan must order prerequisites first, or a card waits forever (#2487)
Topics: security testing

Context: approval-queue's "# needs: M" only counted M as met if M printed its ok earlier in the same run.log. Card #2367 needs #2360, which passed in an earlier gsu run and so was never in the plan again: #2367 was SKIPPED on every run. Same trap when M is in the plan but its section came later by card number.

Rule: when a gate checks "did X happen first", list every place that can prove it (this run, earlier runs, retired), and make the producer run before the consumer (topological order, cycle refused) instead of relying on number order.

Check: a test per source of evidence (earlier run ok -> no grep; none -> grep stays) and one for order, each killed by a mutation (tools/run-mutation).
