# Lesson: a batch job that retries the same oldest items needs a per-item fail count (#4865)
Topics: workers

A queue read "oldest first, take 3" retries a failing item forever and blocks the rest (poison pill). Give each item its own call and time budget, count failures per item, and dead-letter it after 2. Log the whole error (type, budget, stderr tail): a 120-char cut hid the cause for a day. Also check any "same input, skip" guard: it can stop the retry you just added.
