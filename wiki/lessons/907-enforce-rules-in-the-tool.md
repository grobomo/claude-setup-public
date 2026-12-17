# Lesson: a rule that lives only in memory gets broken, put it in the tool (#907)

The manager rule "never OK over a changes review" was only remembered. On PR 667 tools/approve-pr wrote an OK while the saved auto-review for that head said changes. The merge sweep still refused, but the worker got mixed signals. Now approve-pr looks at the newest REVIEW_DIR/pr-N-HEAD12-*.md and exits 5 if it starts with "[auto-review] changes"; a deliberate override needs --over-changes "reason", and the reason goes into the trail comment. Pattern: make the safe path the default and the unsafe path explicit, named and logged.

Check: bash tests/test_approve_pr.sh; the mutation `if bad and over is None:` -> `if False:` fails the exit-5 tests.
