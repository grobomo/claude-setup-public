# Lesson: "once per head" must compare the head, not wait for a state flip that may never come (#4767)
Topics: workers

A "notify once per X" flag that resets only on a side event (a clean CI tick) silently becomes "notify once ever" when that event never happens. Store the X it was sent for (cap_head) and re-arm when X changes. And a log line that claims a record exists should look the record up and name it (an id), so a reader can check it; a claim from a flag goes stale without anyone seeing it (RCA capped-conflict-silent-and-claimed-item).
