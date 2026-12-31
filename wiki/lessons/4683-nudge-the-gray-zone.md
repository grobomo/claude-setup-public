# Lesson: a deny guard needs a quiet nudge beside it for the gray zone, and item text must not ask for hand work (#4683)
Topics: workers shell-and-scripts
<!-- Index: Lesson 4683: nudge the gray zone, no hand-work asks in items || PreToolUse additionalContext once per kind; scan item text -->

- A deny hook (#4380) can only refuse what is clearly hand work. For the rest a PreToolUse hook that prints `hookSpecificOutput.additionalContext` and exits 0 adds a reminder without blocking.
- Keep it rare: one nudge per chore kind per session, or it becomes noise the manager learns to ignore. Log each nudge so `tools/count-hand-chores` can show whether it works.
- The router told the manager to "take over by hand" in its own secretary items (cap_item). A scan over the tools' item text (`tools/check-item-text-no-hand-work`) keeps new asks from landing; an allow list with a stale-entry check lets the known ones go one by one.
