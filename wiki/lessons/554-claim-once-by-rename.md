# Lesson: deliver a one-shot message to a headless run with a hook, and claim it by rename (#554)

A `claude -p` worker cannot receive a message mid-run. A PreToolUse hook can: it denies one tool call and gives the text as the reason (https://code.claude.com/docs/en/hooks). The hook must deliver once even when two tool calls run in parallel: `os.rename(notice, notice + ".shown")` is atomic, so only one caller wins; the loser's rename fails and it stays silent. Reading then deleting would let both deliver.

Router side: write a marker (the P0 key) in the router's own state BEFORE the sudo write into the worker's home. Then a half-failed write is still cleared later, and a tick with no marker makes no sudo call (the feature is inert until used).

Check: `bash modules/claude/continuous-work/tests/test_worker_p0_notice.sh` and the N-cases in `tests/test_route_cards_to_workers.sh`.
