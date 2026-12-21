# Lesson: converting a tool off a hard-coded repo makes the audit allowlist line stale (#1691)
Topics: testing board-and-github

The card-repo audit (#1687) fails on a stale allowlist line, so a PR that converts a tool and a card that forbids editing the allowlist cannot both be green. Name the allowlist lines to remove in the PR body (done here for 3 tools plus read-card, already stale since #1688) so the manager removes them in one change.
