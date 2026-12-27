# Lesson: bind a change's confirmations to the evidence (survey hash, server, key hash) so a stale OK cannot be reused (#3480)
Topics: security testing

run_change.py accepts `survey ok ID HASH12` (first 12 chars of the survey log's last hash) and an approved line that carries the server and a hash of the key. A fixed "yes" would also pass for another survey, server or key. To test a target mismatch that happens during the change (not at the survey), forge a chain-valid survey log with a different IP with AuditLog, since a real survey of a wrong IP stops and never reaches "survey done".
