# Lesson: a PreToolUse hook that times out fails open (#602)

a guard hook must finish, and deny, before its own time limit. Per the hooks docs (https://code.claude.com/docs/en/hooks, "Timeouts"), a timed-out PreToolUse command hook "doesn't block the tool call"; the call goes on through the normal permission flow.

- The card assumed a 60 s default. The docs say command hooks default to 600 s (agent hooks 60 s). Read the doc before trusting a number in a card.
- guard-protected-merge.py could spend 4 x 20 s on gh. Fix: one total budget (45 s) shared by all calls, deny when it is gone, plus an explicit `"timeout": 60` on the hook entry so the limit is known, not a default.
- The docs also list `onFailure: "block"` (Claude Code 2.1.295+), which blocks on timeout. Not used: the self-deny budget covers it, and older versions may reject unknown fields.
- Test with a fake `gh` that sleeps; shrink the budget in a temp copy so the test takes 2 s.
- A mutation that put a fixed 20 s on the local checker call survived: that call is not slow, so it is an equivalent mutant, not a gap.

Check: `bash modules/claude/continuous-work/tests/test_guard_protected_merge.sh` (slow-gh case denies in 2 s).
