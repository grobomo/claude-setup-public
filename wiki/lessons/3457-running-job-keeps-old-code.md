# Lesson: a job that is still running keeps its old code after a deploy, so compare its start time with the deploy first (#3457)
Topics: deploy-and-services workers

A deploy replaces files on disk, but a process that was already running has the old code loaded in memory. Its output after the deploy can still come from the old version, so a fix looks broken (or a bug looks fixed) when it is not.

Check: before trusting a long job's result, run `ps -o lstart= -p PID` for its start time and compare it with the deploy time from `git reflog` (the pull or merge entry with its date). If the job started before the deploy, restart it and judge the new run.
