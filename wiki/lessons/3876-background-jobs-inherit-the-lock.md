# Lesson: a background job started from a lock-holding shell keeps the lock; close fd 9 for it (#3876)
Topics: testing

Stretching restart-claude-work.sh's delayed start from 1 s to 90 s in tests made later tests hang: the `sh -c "sleep 90; ..." &` child inherited the lock fd from the fake Claude and held the lock for 90 s.

Check: start the job with `9>&-` and rerun the whole test file, not only the new case.
