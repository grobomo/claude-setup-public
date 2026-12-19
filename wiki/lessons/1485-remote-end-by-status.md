# Lesson: a remote run's end is judged by the remote's own status, never by a local /proc test (#1485)
Topics: deploy-and-services shell-and-scripts

A remote worker's pid and start time belong to the remote host, so this server's /proc cannot tell if it ended (#1186 skipped them). One ssh "status" per host gives every worker's routes at once; a run missing, not running, or with another pid/start is ended. Fail quiet: ssh down means "unknown", never "ended". Gotcha: old tests that assumed "remote skipped" now need the off switch ROUTE_NOW_REMOTE=0 or a fake ssh.
