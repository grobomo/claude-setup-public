# Lesson: a folded job keeps its flock, and its period becomes the clock tick (#2599)
Topics: deploy-and-services

alarm-agent ran every 10 min under `flock -n`. As a clock job every=1 means one 15 min tick, so it now runs every 15 min (slower, accepted for a dry-run triage). The flock moved into the job script: a slow run must not overlap the next tick. The env (`ALARM_AGENT_FILE=0`) moved too. The test stubs the agent, checks the lock blocks a second run, and a mutation that drops the flock fails it.
