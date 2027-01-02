# Lesson: a gsu run may ask the user only for a secret or a login; everything else comes from an inventory (#4732)
Topics: security workers

A system value (host, path) typed into a gsu prompt is a design bug: the user cannot know it and the step blocks on them. Put it in a root-readable inventory the sysadmin agent fills, and let a lint (tools/check-gsu-steps-no-prompt) refuse any unmarked prompt. Check: `python3 -I tools/check-gsu-steps-no-prompt` prints ok. Gotcha: changing a pinned script changes its sha in the steps file; recompute it or the plan is refused.
