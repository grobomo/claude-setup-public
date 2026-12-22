# Lesson: a setsid child of a oneshot unit still dies with it; start a transient unit and wait for systemd-run (#2048)
Topics: workers
<!-- Index: Lesson: setsid does not escape a oneshot unit's cgroup (#2048) -->

- KillMode=control-group kills every process left in the unit's cgroup at exit. setsid changes the session, not the cgroup.
- Fix: `systemd-run --user --collect --unit=NAME CMD`. Run it with subprocess.run and wait: a Popen'd systemd-run is killed with the sweep before it registers the unit (shown on this host: the plain child and the Popen'd systemd-run both left no file; the waited systemd-run left it).
- A lock file with no .rc is not proof of a live job: test the flock itself.
