# Lesson: an approval must not silence an alert the approval cannot fix (#2656)
Topics: router

An approved PR with red CI is never merged by merge-sweep, so silencing the cap alert on approval left PR 2278 stuck. When a rule suppresses an alert, ask what else must be true for the thing to finish.
