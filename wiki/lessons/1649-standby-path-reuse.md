# Lesson: extend an existing standby path with one more condition instead of a new loop (#1649)
Topics: workers

The #1542 orphan send-back loop already found unrouted PRs, made the route row and started the fix run. Adopting approved conflicts was one extra condition there, so ordering, one-per-tick and route bookkeeping came for free. Test the new branch and the old ones in the same file, so a change to the shared loop breaks one place.
