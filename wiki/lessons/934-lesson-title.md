# Lesson: a CI rule a worker can break must also be a preflight check (#934)

Three worker PRs failed CI on the same rule (a new lesson file's first line must start with `# Lesson:`), because the task text did not say it and `grade-worker-pr --preflight` did not check it. When CI keeps rejecting one thing, add the check to the preflight and name the format in the worker prompt.
