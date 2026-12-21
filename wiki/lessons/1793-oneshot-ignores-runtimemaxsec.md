# Lesson: RuntimeMaxSec= is ignored on a Type=oneshot unit; use TimeoutStartSec= (#1793)
Topics: workers

The plan said the repair unit (Type=oneshot) gets `RuntimeMaxSec=1800` as a hard backstop. `systemd-analyze verify` answered "RuntimeMaxSec= has no effect in combination with Type=oneshot". For a oneshot unit the start timeout covers the whole run, so the unit now has `TimeoutStartSec=1900` (above the 1800 s `timeout` plus its 60 s kill-after, so the inner timeout fires first).

Check: run `systemd-analyze verify --man=no UNIT` on every unit draft; the watchdog tests do.
