# Lesson: a TOTP code is only proof if it never passes through Claude (#249)

A one-time code stops a second use, not a first use by someone who sees it. If the user types it in a chat or GitHub comment, Claude reads it within the 30 s window and can use it before the user's own submit. So the code goes to a root-owned prompt only, and replay state is the matched time-step counter (not the digits), saved before answering yes. Also: lock after 5 wrong tries and clear the count only on success, else guessing can wait out the lock.

Check: `bash modules/security/totp/tests/test_totp_verify.sh`; remove the replay check and T7/T8 fail.
