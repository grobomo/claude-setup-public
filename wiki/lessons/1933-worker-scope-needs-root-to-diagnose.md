# Lesson: a worker cannot diagnose another account's user bus, so write the fallback and a probe (#1933)
Topics: workers
A worker has no sudo and cannot read another account's `/run/user/UID`, but `ss -xl` shows every account's listening sockets and `ps -u USER` its processes. That ruled out a stale socket in a minute. Do not plan a run limiter that needs a feature you cannot test as the target account: gate it on a probe and keep a plain fallback (`ulimit -v` plus `timeout`).
Check: `ss -xl | grep user/UID/` for the target account.
