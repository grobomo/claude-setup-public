# Lesson: a service that sets GH= must also set GH_LIMIT_DIR, or the gh limiter silently turns itself off (#5031)
Topics: github

tools/gh_limit.py treats "GH set, no GH_LIMIT_DIR" as a test with a fake gh and stops logging and blocking (lesson 751). The comms-app units set GH= for a real binary, so every tab poll ran unlimited, uncached and unlogged. A switch keyed on an environment variable that has another real use needs a test over every production caller that sets it.
