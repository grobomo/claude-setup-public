# Lesson: a lint that pairs similar titles must know planned sibling steps ("part of #N", "N/M", UX check) are not duplicates (#1002)

Eight of twelve daily lint lines on 2026-12-17 were sibling steps. Skip them by
a rule on the raw title, and keep identical titles flagged. Reuse the same
log-issue set (`log_issues`) in every check that assumes "open card".
