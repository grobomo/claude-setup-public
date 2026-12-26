# Lesson: a per-file cache keyed by size alone misses same-size rewrites; key by path, size and mtime_ns (#3244)
Topics: testing shell-and-scripts
A rewritten log can keep its byte count (one digit changed). Test it with sed plus `touch -d` to move mtime, and prove the cache is really used with chmod 000 on the inputs (stat still works, open fails), so a test can tell "cache hit" from "re-read".
