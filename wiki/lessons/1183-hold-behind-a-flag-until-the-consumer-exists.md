# Lesson: a "wait for X before alerting" hold must be off until X can actually arrive (#1183)

Card #1183 adds the first half of the review agent: the merge sweep queues manager-queue PRs and should hold its "auto-review refused" alert 30 min for the agent's brief. But the agent that writes briefs comes in a later card. If the hold were on from day one, every refused PR would reach the manager 30 min late for nothing, and the old test "#633 refused: one alert" would have to be rewritten to hide that.

So the hold only applies when a flag file (`review-agent/briefing-on`) exists, which the consumer creates when it goes live. The producer side (the inbox) ships on, so it collects real data in the meantime.

Check: when you build a pipeline in halves, run the OLD tests unchanged after the first half. If one needs editing, the half changed behaviour that only makes sense with the second half: gate it.
