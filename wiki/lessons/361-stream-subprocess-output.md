# Lesson: stream a child's output, never capture it whole (#361)

post-security-digest ran `subprocess.run(capture_output=True)` on journalctl and ausearch. A day of sshd bot noise plus every root exec in the audit log became one string, then split and regexed into copies: 1.9 GB peak, OOM kill, no digest. The fix reads the child with Popen line by line, keeps only counters (and one audit event at a time), and the unit got MemoryMax.

Rules: summarise while reading; keep only what the report prints (top N); cap the unit so a leak kills only itself.

Check: the test feeds 1.5M lines under `ulimit -v 200000`. The old code fails it, the new passes. A first try with 300k lines did NOT catch the old code: size the test until the mutation fails.
