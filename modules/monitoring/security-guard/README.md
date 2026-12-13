# security-guard (#258), phase 1

Flags drift of security boundaries (receptionist tool limits,
Claude settings and hooks, listening ports, timers, token file
modes) against a baseline the user approved. Flag only: it never
reverts anything. Plan: [wiki/plans/security-guard.md](../../../wiki/plans/security-guard.md).

## First time
```
G=modules/monitoring/security-guard
python3 -I $G/check-security-drift.py snapshot
```
Read the snapshot. After the user approves it (a 2FA
confirmation, #249), save it and note the anchor it prints:
```
python3 -I $G/check-security-drift.py baseline --approved URL
```

## Check
`check --anchor SHA [--report OWNER/REPO#N]` exits 0 when clean,
1 on findings. Findings go to a hash-chained log
(`~/.local/state/claude-setup/security-guard/findings.jsonl`,
mode 600); `verify-log` checks the chain. With `--report`, one
summary per distinct finding set is posted (kind and name only,
never values).

## Manifest
`manifest.json`: entries with `name`, `path` or `cmd`, a `filter`
(raw, sorted, grep:REGEX, block:REGEX, settings, ports), `show`,
`ok_rc`, `needs_root` (skipped until phase 3).

## Tests
`bash tests/test_check_security_drift.sh` (18 checks, no network).

Status: script and tests only. Timer and baseline: next, after
the user's approval.
