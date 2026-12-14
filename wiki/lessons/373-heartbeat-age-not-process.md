# Lesson: check the router heartbeat's age, not just whether workers exist

Workers looked "assigned" on the board, but no router tick ran for 1h45 (server load 30, an OOM kill). The heartbeat file said "busy" for every worker, frozen at 07:01.

Check: `date -d @$(python3 -c 'import json;print(json.load(open("router-heartbeat.json"))["time"])')`. If it is more than 10 minutes old, the board is lying; look at `journalctl --user -u claude-wake` for long runs.

Also: `timeout N cmd` without `-k` waits forever for a child that ignores TERM.
