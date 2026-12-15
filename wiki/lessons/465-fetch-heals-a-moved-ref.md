# Lesson: a "refuse if the ref moved" test must stop the fetch from healing it (#465)

`git fetch` force-updates `origin/main`, so a forged local ref is repaired before the `ls-remote` compare. My first test (forge the ref, expect "refused") failed for that reason: the tool was already safe, the compare was never reached. To test the compare itself, change the fetch refspec so it no longer touches `origin/main` (`git config remote.origin.fetch +refs/heads/main:refs/remotes/origin/other`).

Check: mutate the compare to `if False:`; test 24 in tests/test_approval_queue.sh must fail.
