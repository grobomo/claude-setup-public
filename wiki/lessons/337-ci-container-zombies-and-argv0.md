# Lesson: in a CI container, killed orphans stay in /proc as zombies, and argv0 can be "coreutils": check the process state and use comm (#337)

PR #103's remote-workers job failed 3 checks that passed when written. Two causes, both in how the test container differs from a real host:

1. GitHub starts a `container:` job with PID 1 = `tail -f /dev/null` and runs each step with `docker exec`. `tail` never calls wait(), so an orphaned process that dies stays a zombie (state `Z` in field 3 of /proc/PID/stat) with its old session id. worker-launch's stop waited "until no process of the session is left", so it always waited the full 10 s and printed "killed" instead of "stopped" (checks 6a, 7d). Reproduced in a podman container with the same PID 1: after SIGTERM to an orphaned session, both members were still listed, state `Z`.
2. The almalinux:10 image now ships coreutils as one multi-call binary: `/usr/bin/sleep` is a script starting `#!/usr/bin/coreutils --coreutils-prog-shebang=sleep`. So argv0 of `sleep 301` is `/usr/bin/coreutils`, and sweep printed `coreutils` (check 4a). `/proc/PID/comm` (the kernel task name, from the file that was exec'd) still says `sleep`.

Source: the job log ("Initialize containers": `docker create ... --entrypoint "tail" almalinux:10 "-f" "/dev/null"`), proc(5) (`/proc/pid/stat` field 3 "state", `Z Zombie`; `/proc/pid/comm`), and the runs above.

Rule: when scanning /proc, treat `Z` as gone (it is dead and cannot be signalled), and name a process by `comm`, not by argv0. Do not rely on PID 1 reaping inside a container.

Check: modules/remote-workers/tests/test_worker_ctl.sh checks 4a, 6a, 7d in the CI `remote-workers` job.
