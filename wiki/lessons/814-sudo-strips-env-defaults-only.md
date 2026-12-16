# Lesson: a root-installed launcher cannot see the caller's env, so test the default (#814)

worker-launch runs through sudo and builds its own child env, so ROUTE_OOM_ADJ set on the router never reaches it: only the default 600 applies remotely. The env switch exists for tests and for a host-local override only.

Also: a card that says "gsu step" can mean the wrong channel. A remote host is changed by a deploy-fleet request (wiki/queue/deploy-requests.json), not by a local gsu-file (its prefixes are local paths).

Check: tests/test_worker_launch_oom_adj.sh builds the script from the module and runs it with a fake choom on PATH.
