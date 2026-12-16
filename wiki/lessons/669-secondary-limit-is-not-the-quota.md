# Lesson: a GitHub 403 can be the secondary limit while the quota is fine; back off, never retry at once (#669)

On 2026-12-15 the router and board sync stalled with 403 "secondary rate limit" while REST and the core quota were fine. The secondary limit punishes bursts (many calls in a short time), not the hourly total, so looking at `gh api rate_limit` shows nothing wrong. Retrying straight away extends the block. Three tools each fetching the whole project, plus every `gh issue` / `gh pr` call (they use GraphQL too), made the bursts.

Two test traps: a sleep-less fake must also clear the "blocked until" file, else the next retry sees a long block and fails fast; and a "retry limit" check that the for-loop already enforces is dead code that no test can catch (the mutation said NOT CAUGHT; deleting it was right). Tests that swap gh for a fake must not write the real state dir (it would hand the real router a fake cards cache), so state is off when GH is set without GH_LIMIT_DIR.

Check: force a 403 secondary-limit answer from a fake gh and count calls and sleeps: 3 calls at most, growing waits, none at all if the block is still on. See wiki/howto/gh-rate-limit.md.
