# Lesson: an approval record needs a text hash, an expiry and one use (#249)

A "yes" record that only says "id r1 approved" can be reused for a different change, for hours, many times. So the record stores sha256 of the exact text, `check` compares it to the text being done now, it expires after 10 min, and `--consume` renames it (atomic, one winner). Also the id must never be requestable again after use: my own test found that after consume, the id was free and a new request with it was accepted. And the record dir must be root-owned and not group/other-writable, else anyone can forge a "yes" by writing a file.

Check: `bash modules/security/totp/tests/test_approve.sh`; drop the hash compare and T6 fails, drop the expiry and T8 fails.
