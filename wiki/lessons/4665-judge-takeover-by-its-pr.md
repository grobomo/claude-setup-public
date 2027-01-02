# Lesson: a run that works on someone else's PR must be judged by that PR, so the card has to name it (#4665)
Topics: workers testing
<!-- Index: Lesson: judge a takeover run by the PR it took over (#4665) -->
- The router's "did the run produce a PR" check looked for the worker's own PR for the card. A takeover run edits another worker's PR, so two good runs counted as failures.
- Rule: when a card's work lands somewhere the router does not look by default, put one machine-readable line on the card (`Takeover: PR N`) and make the success check read it. Count every kind of work (commit, body edit, comment), not only commits, and ignore the router's own comments.
- Test: tests/test_route_takeover_pr.sh runs a fake PR with each kind of change.
