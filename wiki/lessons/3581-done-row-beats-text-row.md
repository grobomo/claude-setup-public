# Lesson: an append-only log needs a "done" row, and order decides who wins (#3581)
Topics: runner

A log you only append to cannot delete a job. Append a done row and let the reader replay in order: a later text row (same key) re-opens the job. Also match keys in titles with a boundary check, so dl-bbbbbbbb-a does not hide dl-bbbbbbbb.
