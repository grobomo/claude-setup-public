# Lesson: a status line must be re-checked whenever a new reason to wait is added, or it keeps naming the old one (#4887)
Topics: workers

The router printed "waiting for the auto reviewer" for every review row, long after blocked cards and .ok reviews became other reasons to wait. Triage believed the line and chased the wrong thing for 19 h (wiki/rca/0247-review-wait-line-names-wrong-wait.md).

Rule of thumb: when you add a new hold or gate, grep for the status text that describes that state and give the new case its own words, with a test per case.
