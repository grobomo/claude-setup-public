# Lesson: a defer closes one item, so the alert key needs a quiet rule of its own (#4802)
Topics: workers testing
A detector that files an item each time its key returns will refile after every defer unless it reads who owns the problem. Check owner and defer state before filing, and fail open when the owner has no card.
