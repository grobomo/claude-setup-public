# Lesson: a second tool fetching the same repo needs the first tool's lock plus one retry (#775)

approval-queue ran `git fetch` while deploy-main fetched the same live tree. Git refused with "incorrect old value provided" (two updates of origin/main at once). deploy-main already took `flock` on its lock file; approval-queue did not. Fix: take the same lock file (poll with LOCK_NB up to a timeout, since Python has no blocking flock with timeout), fetch, retry once. On lock timeout fetch anyway: the retry covers the race, and refusing would be worse.

Tests: hold the lock with `flock FILE sleep N &` and check the run waits; a PATH shim `git` that fails the first fetch tests the retry.

Check: `bash tests/test_approval_queue.sh` (tests 48-51).
