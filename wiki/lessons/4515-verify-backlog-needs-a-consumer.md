# Lesson: a queue with no consumer fills silently; count it next to the idle workers (#4515)
Topics: workers

A state that only a user can end (Verify) grows when the user is away. Pair every such queue with a worker job and put its size in the idle signal.
