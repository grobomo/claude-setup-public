# 249: build the hook, not the channel

Lesson: when a choice (ntfy vs web push) belongs to the user, ship a small channel-agnostic hook that is off by default, not a guess.
- The hook runs as root, so its config file gets the same owner/mode check as the secret, and the command runs without a shell.
- Best-effort: a dead push service must not block the approval request.
- Test: world-writable file is not run; failing command does not fail the request.
