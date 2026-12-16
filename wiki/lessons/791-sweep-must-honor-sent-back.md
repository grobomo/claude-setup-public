# Lesson: every merge path must check "sent back" (#791)

The merge sweep merged PR 564 on green CI and a clean auto-review although the manager's "changes" comment was newer than the head commit (2026-12-16). Gates 1-4 of self-merge-pr look at code, CI and review, not at the conversation. "Changes requested" lives in route-prs ("changes"), which the router already used for fix runs but the sweep never read.

- When a new automatic actor can act on a PR (merge, close, label), ask: which existing signal says "a human stopped this"? Read the same signal the router reads, not a copy of its rule.
- If the signal cannot be read, wait; do not guess "not sent back".
- Check: `bash tests/test_route_merge_green_prs.sh` (the "sent back" cases); mutate `if back:` to `if False:` and it fails.
