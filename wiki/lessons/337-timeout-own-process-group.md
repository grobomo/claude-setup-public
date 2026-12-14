# Lesson: `timeout` moves itself into its own process group, so stop a run by session, not by group (#337)

worker-launch starts claude as `setsid` leader -> `bash -lc 'exec timeout ... claude'`. A first idea for stop was "kill the leader's process group". That misses claude: GNU `timeout` calls setpgid(0, 0) unless `--foreground`, so it and claude get a new group. They stay in the leader's session, so stop signals every process whose session id (field 6 of /proc/PID/stat) is the leader's pid.

Seen on this server (coreutils 9.5), `setsid -w bash -c 'timeout 5 sleep 4 & ps -o pid,pgid,sid,comm --sid $$'`:

```
    PID    PGID     SID COMMAND
3277500 3277500 3277500 bash
3277501 3277501 3277500 timeout
3277503 3277501 3277500 sleep
```

Source: the run above, and `timeout --help` (coreutils 9.5): with `--foreground`, "children of COMMAND will not be timed out".

Rule: when a launcher wraps a command in `timeout`, kill by session id, or pass `--foreground` and accept that grandchildren are not killed on timeout. Test it: start a run, stop it, then `pgrep` for the child must find nothing.

Check: modules/remote-workers/tests/test_worker_ctl.sh check 6b ("whole session gone").
