# Lesson: a clock job wrapper must exit 0 when its host config is missing, or it fails the shared tick (#2524)
Topics: clock testing

The sender `send-push-subs` exits 2 when its env is unset. Run as a systemd unit, that only failed its own unit. Folded into the clock, the same exit would mark the whole tick failed every 4 ticks on a host that has not set it up yet. The job wrapper checks the env first and exits 0 silently, like `third-watcher-ping` does for its URL file. Folding a job also adds its timeout to the clock unit's budget: raise `TimeoutStartSec` (tests/clock/test_jobs_d.py checks it).
