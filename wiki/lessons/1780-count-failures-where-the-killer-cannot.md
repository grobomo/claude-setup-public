# Lesson: after a kill -9 only the next pass can count the failure, so count from durable records (#1780)
Topics: workers testing

A killed runner cannot write "I failed". The dispatcher therefore writes a `dispatch` journal entry before the run and treats "no `handoff` entry after it" as the failure, so the count survives any kill and any host. A scenario must kill the whole scope: run-task starts claude in its own process group, so killing only the runner's group leaves claude alive (my first kill-9 scenario passed the check "killed" but claude kept running; I check the process is gone before moving on).

Gotchas: a fake run-task started with `python3 -I` must be Python, not shell. A scenario that fails can leak a blocking claude; the helper kills every process whose command line holds the scenario's temp dir. `systemd-analyze --user verify` needs a throwaway XDG_RUNTIME_DIR (a hook enforces it).

Check: `bash tests/test_runner_dispatch.sh` (mutations of the limit and the failure counting are CAUGHT).
