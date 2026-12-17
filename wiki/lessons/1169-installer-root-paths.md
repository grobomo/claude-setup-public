# Lesson: an installer that rewrites one path prefix breaks a unit that points elsewhere in the repo (#1169)

install-role-agents.sh only rewrote the role-agents directory path. A unit that runs a script under tools/ would have kept the hard-coded ~/claude-setup path and missed a checkout elsewhere. Rewrite the repo root as a second, less specific rule, and test the installed unit for the root paths.
