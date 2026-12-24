# Lesson: a fold must keep the unit's working directory, not only ExecStart (#2611)
Topics: clock systemd

The old role-agent-planner.service set `WorkingDirectory=` because gh finds the repo from the cwd (#1006). A clock job inherits the runner's cwd, so the job does `cd` to the role-agents dir before the flock call and its test checks the cwd the script sees. Also keep the service PATH and the `flock -n` lock name, so an old run and a new one never overlap. The installer now retires the unit by name (RETIRED list), which also disables it on hosts that still have it.
