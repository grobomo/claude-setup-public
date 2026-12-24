# modules/briefing/units: retired (#2569)
<!-- Index: briefing units README || the old briefing timer units are gone; the clock job replaced them -->

The daily briefing user service and timer were removed (#2569, part of #1728). The briefing now runs as the clock user job `modules/clock/user-jobs.d/post-daily-briefing` (10:00 America/Chicago, via the manifest `tz`). `modules/briefing/install-briefing-timer.sh` disables and removes the old units on a host that still has them.

No files remain here.
