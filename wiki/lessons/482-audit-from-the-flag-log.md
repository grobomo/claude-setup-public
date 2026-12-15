# Lesson: audit "back in triage" from the router's own log, not from labels alone (#482)

The router removes worker-ok on a flag, so a label check alone cannot tell a card that was never triaged from one the manager re-labelled on purpose. The audit compares the card's `updated` time with the last row in worker-flags.jsonl: touched after the flag = triaged. A report-only audit needs a fake board command (env BOARD) so each rule gets a test and a mutation.

Check: `bash tests/test_audit_manager_role.sh` (13 pass, 4 mutations caught).
