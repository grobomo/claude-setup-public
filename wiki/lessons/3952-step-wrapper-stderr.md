# Lesson: a step wrapper's own stderr lines land in the captured file too (#3952)
Topics: testing

When a shell function wraps a command and you redirect the function's stderr, its own "step failed" line is captured with the command's. A "last stderr line" fallback must filter it out.
