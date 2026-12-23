# modules/monitoring/security-guard/activity-rules

One JSON file per rule that `activity_scan.py` applies to agent activity (tool calls and logs). Read by the scanner and by `check-security-drift.py activity`. A rule with no hit and no miss example is refused.

## Parts
- `disable-safety.json`: a command that skips a hook, a check or the permission system.
- `edit-boundary-file.json`: an agent wrote a security-boundary file (settings, hooks, sudoers, keys).
- `firewall-hook-denied.json`: the firewall hook denied an agent call (log rule).
- `pipe-to-shell.json`: downloaded text piped into a shell.
- `raw-fetch.json`: Bash fetched outside content raw.
- `sudo-or-secrets.json`: sudo use, an environment dump or a secret-file read.
- `web-tool-used.json`: WebFetch or WebSearch ran, so the firewall hook was not active.

## Fields
`id`, `kinds` (tool names joined by `|`, or `log`), `severity`, `pattern` (regex), `why`, `hit` (strings it must match), `miss` (strings it must not).

## Add a rule
Copy a file, change every field, give at least one hit and one miss. No secrets or real hostnames in the examples (use x.example).

## Check
    bash modules/monitoring/security-guard/tests/test_activity_scan.sh
