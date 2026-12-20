# Lesson: a conflict-only rebase of a P0 PR needs its own, higher limit (#1579)
Topics: workers board-and-github

PR 1160 (a p0-of-1420 card) used its fix runs, then main moved and the PR conflicted three times. The shared rebase limit (MAX_REBASES=3) ran out and the router raised STUCK PR. A P0 card is when main moves fastest, so a rebase (no review work, not counted in MAX_FIXES) is cheap there and the stuck PR costs the manager more. Now a card that is N or labelled p0-of-N gets MAX_P0_REBASES (3) more, and the cap alert names the conflicting files (tools/pr-conflict-files, git merge-tree) so the manager sees at once what to resolve.

Check: tests/test_route_fix_cap.sh C8, C8b, C8c, C8d.
