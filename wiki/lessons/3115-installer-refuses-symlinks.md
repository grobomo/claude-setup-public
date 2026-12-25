# Lesson: a root installer checks every path for symlinks before the first copy (#3115)
Topics: security shell-and-scripts

A root copy that follows a symlink writes outside its target. Check sources, targets, .tmp paths and target dirs first, so a refusal leaves nothing half-copied. Test it by symlinking each one and asserting the other side stays empty.
