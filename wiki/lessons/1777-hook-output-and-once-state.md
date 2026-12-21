# Lesson: a "tell the model once" hook needs a seen file written before it prints, and extra-context JSON (#1777)
Topics: testing workers

A PostToolUse hook runs after every tool call, so "print the bell" must mean "print what is new". The bell hook keeps `RUN_DIR/bell.seen` and writes it BEFORE printing: a crash between the two loses one bell line, never repeats it. Plain stdout of a PostToolUse hook is not shown to the model; the line goes in `hookSpecificOutput.additionalContext` JSON. A hook that only informs must exit 0 on every error (a bell must never block a tool call), unlike the deny dispatcher.

For the 70k handoff the hook has no token count in its input: it reads the last assistant `usage` from the transcript (spike caveat: needs session persistence on).

Check: `bash tests/test_hooks_bell.sh` (the mutation "bell on every call" must say CAUGHT).
