# Lesson: put a retire switch at the top of main(), before any state read, so "new" provably touches nothing (#1858)
Topics: workers testing

A switch checked inside run() would still save "seen" state first. Checking it first in main() and proving it with a checksum of every state file (not just the task file) shows the no-op writes nothing. Unknown or missing switch reads old (cutover.get), so the default is the old behaviour.
