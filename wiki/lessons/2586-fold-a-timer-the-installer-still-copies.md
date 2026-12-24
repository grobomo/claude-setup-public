# Lesson: do not delete unit files an installer under set -eu still copies (#2586)
Topics: deploy-and-services

- Context: ci-health.timer moved to the clock (every 15 min tick). install-continuous-work.sh (set -eu) copies ci-health.service and .timer in a loop; deleting the files would abort the install.
- Rule: retire the unit in retired-units.d (the installer removes it right after copying) and keep the files until a card may edit the installer's loop.
- Cadence: the watcher ran every 5 min and the CI role every 10; both now run once per 15 min tick (run-ci-health.sh runs a job when due, so period 300/600 are met). The 06:30 report runs at the first tick after.
