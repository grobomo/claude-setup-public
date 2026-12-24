# Lesson: a folded job must load the env file its old service read (#2589)
Topics: deploy-and-services

audit-manager-day.service had `EnvironmentFile=-%h/.config/claude-setup/audit-manager-day.env`. A clock job has no such line, so the job script sources the file itself (`set -a; . file`). Before a fold, read the .service for EnvironmentFile, Environment, Nice and timeout, and carry each into the job or its json. The test puts a fake HOME with an env file and checks the tool saw it.
