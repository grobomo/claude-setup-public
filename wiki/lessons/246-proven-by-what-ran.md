# Lesson: a routing setting is only proven by what ran (#246)

The plan to save tokens sets a subagent model by env var and agent files, but the docs list four places that can override each other, and an open upstream bug reports silent fallback to the parent model. So the check reads the model recorded in the subagent output, not the setting. Gotcha: the meta/transcript format is Claude Code internals; the tool fails loudly on a format it does not know, so a format change shows up as an error, not as "0 Opus". Check: mutate the Opus flag off and see a test fail (done).
