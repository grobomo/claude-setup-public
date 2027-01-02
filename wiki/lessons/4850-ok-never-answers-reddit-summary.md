# Lesson: an OK judges code, so it must never clear an ask that is not about code (#4850)
Topics: workers testing

A Reddit summary is answered only by a push or "Reddit: no change". route-prs let a newer auto-review .ok clear it (#2583 rule for send-backs) while the merge sweep still held the PR: 6 h stall. When two paths decide one thing, test the real event order (summary, then .ok 4 s later), not just each path alone.
