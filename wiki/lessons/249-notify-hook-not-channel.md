# Lesson: when the user owns a choice, ship an off-by-default hook, not a guess (#249)

The push channel (ntfy or web push) is the user's call, so `approve request` runs a command from a config file instead. The hook runs as root, so its file gets the same owner and mode check as the secret, and the command runs without a shell. It is best-effort: a dead push service must not block the request.

Check: `bash modules/security/totp/tests/test_approve.sh`; drop the mode check and T19 fails.
