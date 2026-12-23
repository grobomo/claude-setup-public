# Lesson: a "local ref differs from the remote" check races with merges; fetch once more before refusing (#2444)
Topics: git

A guard that runs `git fetch`, then `git ls-remote`, then compares refused real work when a PR merged between the two calls (queue-ask, 2026-12-23). The fix is one more fetch on a mismatch: a merge race heals, a moved local ref (the thing the guard is for) still differs and is still refused. Test it with a fake git that moves the remote once, every time, and that fails the second fetch.
