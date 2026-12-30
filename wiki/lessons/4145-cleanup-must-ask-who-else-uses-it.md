# Lesson: an automatic cleanup must ask "who else names this file?" and "is it really finished?", not trust its own old list (#4145)
Topics: testing shell-and-scripts

retire_tests deleted a test it believed only its card used, but a later tool (repin-queue-steps) and a later list (the hermetic allow-list) also named it. A fixed list of "what to clean with it" goes stale as the repo grows; a `git grep -F PATH` for other users does not. Likewise "all steps passed" is not "applied" when a step only starts a detached job: read that job's result file.
