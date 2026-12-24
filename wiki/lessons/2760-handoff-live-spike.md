# Lesson: warn for the handoff well below the limit, since one tool result can add 20k tokens (#2760)
Topics: testing workers

A live `claude -p` run read about 20k tokens per Read call, so the PostToolUse hook first saw 59k and then 80k: the "write your handoff" warning set for 70k fired 10k late. The model then wrote a complete, honest handoff and the next PostToolUse stopped the run. So the two-step design (warn with `additionalContext`, stop once the handoff file exists) works, but the threshold must leave room for one large tool result.

Check: in the kept output of the spike (wiki/howto/claude-p-handoff-live-spike.md) the `action=warn` line shows the first count past the limit; the gap to the limit is the overshoot.
