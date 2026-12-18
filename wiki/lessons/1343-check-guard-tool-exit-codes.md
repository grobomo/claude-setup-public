# Lesson: a script that calls a guard tool must stop when the guard says no (#1343)

My hand-merge train ran `tools/approve-pr N >/dev/null 2>&1` and then went on to post "Manager: OK" and merge. approve-pr refuses (exit 1) when the auto-review asks for changes, but the train never looked at the exit code. PR 1045 merged over a "changes" review.

A guard that only prints "refused" protects nothing when its caller throws the output away and continues. Hiding the output (`>/dev/null 2>&1`) makes it worse: nobody sees the refusal either.

Fix: `if ! tools/approve-pr N; then echo "N: refused"; break; fi`. Test: run the train against a PR whose head has a `changes` review; it must log "refused" and not merge.

**Lesson:** every call to a guard (approve, check, verify, lint) in a script needs `if !` or `|| exit`. Grep scripts for guards called without one.
