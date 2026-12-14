# Lesson: size servers by peak memory, not a snapshot (#319)

**Lesson:** a `ps` RSS snapshot of a worker said ~250 MB, so a 955 MB server looked like room for two workers. The slice's MemoryPeak said 451-600 MB, and one worker had already been OOM-killed at 600M. Sizing from the snapshot would have put the remote worker on a cap that kills it.

Check the peak and the kill count per worker slice:

    U=$(id -u WORKER)
    S=user-$U.slice
    systemctl show $S -p MemoryPeak
    G=/sys/fs/cgroup/user.slice/$S
    cat $G/memory.events

`max` = times it hit the cap, `oom_kill` = kills. Size from the peak, plus margin.

Related gotcha: an account that runs an ssh forced command (`command=` in authorized_keys) needs a real login shell; sshd runs the command through it (`man sshd`, LOGIN PROCESS). `/sbin/nologin` breaks it; `restrict` and `command=` are the guard.
