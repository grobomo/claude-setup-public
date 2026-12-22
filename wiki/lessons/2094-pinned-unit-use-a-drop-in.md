# Lesson: when a unit file is hash-pinned by a queued sudo step, add settings with a systemd drop-in, not an edit (#2094)
Topics: deploy-and-services
<!-- Index: Lesson: pinned unit, use a drop-in (#2094) -->

Card #2094 asked to set `CLOCK_JOBS_DIR` in `modules/clock/clock.service`. That file is pinned by sha256 in `wiki/queue/2073.steps` (a `gsu-file` step waiting for approval), and `tests/test_queue_2073_steps.sh` failed as soon as the unit changed: editing it would silently change what an approved sudo step installs.

A drop-in (`clock.service.d/jobs.conf`, see `man systemd.unit`, "drop-in" directories) adds `Environment=` and `EnvironmentFile=` lines without touching the pinned file. Check: `grep -rn FILE wiki/queue/` before editing any unit or installed file.
