# Lesson: to find stale references to a moved path, blank out the NEW paths first, then allow a "/" before the old one (#3973)
Topics: shell-and-scripts testing

A path-boundary regex that rejects a "/" before the old path misses real references such as `%h/repo/tools/x` in a unit file or `../../tools/x` in a wiki link. The first test run caught exactly those two misses. Allowing the "/" gives false hits on the new path (`archive/tools/x` contains `tools/x`). The fix is to replace every NEW path in the line with a placeholder before matching. A false hit is cheaper than a miss: a person can read past a false hit, but a missed reference breaks the move.
