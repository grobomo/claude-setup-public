# Lesson: a child started with & from a oneshot unit dies when the unit ends; start long work with systemd-run (#1654)
Topics: deploy-and-services

The flow alarms run inside claude-flow.service (Type=oneshot). An action that must outlive the tick (a 16 min router pass) cannot just fork: systemd stops the whole control group when the main process exits (systemd.kill(5), KillMode=control-group is the default). `systemd-run --user --no-block --unit=NAME` starts it in its own transient unit instead, and the fixed unit name doubles as the lock: `systemctl --user is-active NAME` says if a pass already runs.
