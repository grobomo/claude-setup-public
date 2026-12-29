# 0058: remote worker status froze at one time for two workers and nothing alarmed
<!-- Index: RCA 0058: remote worker status stale (record-claude-status.py hard import of status_log; no staleness alarm) || the app showed claude5 and claude6 idle since 12-28 17:48 while claude5 pushed until 12-29 20:11Z (#4135, part of #1728) -->

Found: 2026-12-29, planner draft dl-a9949d9d. Part of #1728.

## Symptom
The app showed claude5 and claude6 "idle since 17:48" (12-28). `worker-ctl status` on their host returned the same newest status file time for both, yet claude5's PR 3684 (#4102) got commits until 2026-12-29 20:11Z. The freeze is 2 min after b91e652c8 (#3896) merged at 17:46 CST; that commit made record-claude-status.py import status_log.

## Evidence limit (read this)
This RCA was written by a worker with no access to the remote host. The cause below is read from the code and the timing; it is NOT confirmed from the remote files. The first step of the follow-up is to check the three facts in "How to confirm".

## Cause chain
1. Why did the status file stop? The PreToolUse hook is run with `python3 -I` from a clone. The merge made the hook start with a bare `import status_log`, a second file next to it. Python's import error is not caught, so the hook died before `save()` and wrote nothing. Both workers share the host and the clone, so both froze at the same minute (matches the symptom).
2. Why would the file be missing? Hooks on a remote host run from that host's copy of the repo, which is updated on its own schedule. A copy that has the new script but not status_log.py (or the reverse during an update) fails. The two files were treated as one unit; nothing makes them one.
3. Why was a history log allowed to break the status line? status_log's own docstring says "never raises", but that covers its writes, not its import. A nice-to-have feature sat on the critical path of the must-have one.
4. Why did nobody see it for ~24 h? `check-remote-worker-status` (#833) only checked that a status exists (non-null), not that it is current. A frozen file is non-null.

## How to confirm (remote host)
- Run the hook by hand with a sample tool-call JSON on stdin; a traceback with ImportError proves step 1.
- `ls` the hook's directory: is status_log.py there?
- Which clone does the worker's settings.json point at, and is it behind main?

## Fix
- record-claude-status.py: a failed `import status_log` falls back to a no-op stand-in. Status and task lines keep working; only the history log is lost.
- check-remote-worker-status: exit 1 and raise pain (tool_crash) when a worker has a route "running" but its newest status file is older than 30 min (env STATUS_STALE_S).
- Test: tests/test_remote_status_fresh.sh. It fails on the old import (status lost) and on a missing stale check. Mutations in the PR.

## Why nothing caught it
- Nothing compared the status time with the route state, so a frozen file looked fine.
- No test ran the hook with one file of the module missing.

## Research
- Python docs: `ImportError` is a normal exception and may be caught around an optional import (docs.python.org/3/tutorial/errors.html). Community opinion: not checked, Reddit is not reachable by workers.
