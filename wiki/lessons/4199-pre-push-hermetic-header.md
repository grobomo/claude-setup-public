# Lesson: a new rule enforced only in CI is learned one CI round late; add a grep-only pre-push twin that reuses the same pattern (#4199)
Topics: workers testing

The hermetic header rule (#4089) landed with a whole-suite CI test only. Four worker PRs went red on it the same day (RCA 0071). A per-file grep in .githooks/pre-push, with the same pattern and allow-list, refuses the push in under a second. A test checks both files hold the same pattern, so the two cannot drift into two rules.

Check: when a rule lands, ask "where does a worker first hit it?"; if the answer is CI, add a cheap pre-push check and a worker-notes line.
