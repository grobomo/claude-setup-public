# Lesson: test container flags with a real throwaway run, not only a fake podman (#549)

A fake `podman` checks that the script passes the right flags. It cannot tell whether those flags work on this host. For #549 the fake-podman tests all passed, then one real `podman run` with the plain AlmaLinux base image (offline, same flags) showed two things the fakes could not:
- `--init` failed for this account: `exec container process /run/podman-init: No such file or directory`, although `catatonit` is installed (`rpm -q catatonit`). A one-shot container does not need it (bash is PID 1, the scripts stop their own children), so the flag was dropped.
- In `almalinux:latest`, a script with `#!/bin/sh` failed with "cannot execute: required file not found", while `#!/usr/bin/bash` and `/bin/sh -c` worked. Not chased (it only drops one sample item), but worth knowing when a script "is there" and still does not run.

The same run also proved what matters most: the sample-data app answers 200 on all 7 pages with `--network=none`, and `/sys/fs/cgroup/memory.peak` is readable inside the container (cgroup v2), so the run can report its own peak RAM.

Check: after writing a container script, run it once for real with the cheapest image that has the needed tools, read its full output, then remove any image you pulled (`podman rmi`) so the server is unchanged.
