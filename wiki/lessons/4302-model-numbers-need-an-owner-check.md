# Lesson: a number in model output that drives a destructive action must be checked against who owns the target (#4302)
Topics: router security

A split item's `replaces_pr` (model output) made the router run `gh pr close` on any positive number (#4228). A typo or a wrong guess could close another worker's PR. The fix keeps the number only when it names an open PR whose title belongs to the card being split, and refuses to close when the repo for `-R` is unknown (gh would act on the cwd's repo).

Pattern: before acting on an id from untrusted text, look it up in data you fetched yourself, and check the link back to the request (same card). Warn and skip, never guess.
