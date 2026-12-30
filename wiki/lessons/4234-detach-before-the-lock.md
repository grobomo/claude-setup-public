# Lesson: when a clock job goes detached, keep cheap no-op checks before the launch and the lock inside --run (#4234)
Topics: deploy-and-services testing

A detached launcher that takes the flock itself would hold it only for the instant of `systemd-run --no-block`, so it would guard nothing; the lock belongs in the `--run` path, where the work runs. A cheap check such as "role file missing" belongs before the launch, so a host that never walks starts no transient unit. Pick MAXSEC from the code's own subprocess caps when the log has no measured runs (here 1200+1200+300 s in run_ux_chain, so 3000 s).
