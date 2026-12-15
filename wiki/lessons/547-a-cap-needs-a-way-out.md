# Lesson: a retry cap needs a way out and a loud failure (#547)

The router capped fix runs at 2 per PR. Two P0 PRs used both runs; the manager then asked for a rebase on the SAME head. The "extra run" rule only looked at a new head, so no run started, and merge-sweep still logged "its worker rebases it". Two workers sat idle during the P0.

Rules of thumb:
- A cap on automatic retries must still let a NEW human ask through. Key it on something that cannot repeat: here the review time versus the last run's start time (the run itself moves the clock past the review, so one review gives one run).
- Never log a promise ("its worker rebases it") from a place that cannot know the worker will. Read the state that decides it (fixes.noted), or say nothing.
- When the cap blocks, tell a human once (secretary item), not only a card note nobody reads.
- Bound every bypass too: P0 rebases skip the cap but have their own cap (MAX_REBASES), so a broken rebase cannot loop every 10 min.

Check: tests/test_route_fix_cap.sh (13 checks); mutate `ask_at > last` to `>= 0` and C3 fails.
