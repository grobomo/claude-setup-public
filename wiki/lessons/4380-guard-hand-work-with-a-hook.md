# Lesson: enforce "do not do X by hand" with a per-role hook, not a memory note (#4380)
Topics: workers testing

A role rule ("manager delegates") holds only if a PreToolUse hook installed in that role's settings denies the action and names the right tool. Install it per account: the same hook in a worker's settings would break the worker.

Gotcha: the hook fails open on errors, so a test that only checks "allowed" passes even when the hook crashes (a regex held as a string made every check exit 0). Always test denied forms too.

Check: `bash tests/test_deny_manager_hand_work.sh`.
