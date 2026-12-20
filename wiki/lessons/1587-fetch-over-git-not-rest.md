# Lesson: read "what changed" with a local git fetch, not the REST compare (#1587)
Topics: workers testing

A sweep that called the REST compare twice per behind PR on every tick used up the REST quota (#1581). git fetch uses the git protocol, which has no REST quota. Keep REST only as the fallback, and keep tests hermetic with an "off" switch (FILES_GIT_REMOTE=off) so old fake-gh tests do not fetch from the real remote.

Check: tests/test_files_overlap_git.sh counts gh calls on the git path (must be 0).
