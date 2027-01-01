# Lesson: a list shorter than the source's own count is a failed read, never a set of gone items (#4770)
Topics: board-and-github testing

Ask a paged API for its total and compare it with what came back. Acting on "absent" (stop, adopt, delete) from one read is a one-tick decision on possibly partial data: require two ticks, or skip the pass. Gotcha: the fallback must not itself write a short result into a cache.
