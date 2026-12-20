# Lesson: a client that parses every reply as data turns an error reply into "undefined"; check the shape first and keep a last good copy that writes do not clear (#1632)
Topics: comms-app testing

Symptom: under a GitHub rate limit, cards opened as "#undefined undefined" with no messages, while "View in GitHub" worked.

Cause: `/api/issue/N` answered 502 `{"error": ...}` when the GitHub read failed and no cached copy was under 10 min old. The page called `r.json()` and drew `d.title` without checking. The cache could not help: any write (`gh -X`) clears it, and it drops copies older than 10 min.

Fix: a separate last-good store (LAST_GOOD) that writes do not clear. A failed read serves that copy, marked `stale` with its time, and the page shows "GitHub not reachable, showing copy from TIME". With no copy, the 502 carries the GitHub link and the page shows a plain message.

Reuse: when a cache is cleared to stay correct after writes, keep a second copy for "GitHub is down" only, and always mark it as old.
