# Lesson: scan each item alone, so one private-data hit costs one item, not the whole post (#3963)
Topics: workers testing

A scan of the joined text only says "something hit". Re-scan each item's own rendered lines to find which, drop those, then rescan the rest: a hit that sits in no single item still blocks the post. **Lesson:** when you back up a file before a mutation, check the copy worked; a stale file in a shared /tmp restored old code over mine.
