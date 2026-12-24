# Lesson: folding a timer into the clock must not delete a .service a path unit still uses (#2571)
Topics: deploy-and-services

- Context: claude-sudo-audit-post had a .path unit (runs at once on a new audit) and an hourly .timer, both starting one .service. Only the retry timer moved to the clock.
- Gotcha: the retire loops read retired-units.txt and remove OLD.timer AND OLD.service, which would break the path unit. They now keep the .service when OLD.path exists.
- Cadence: the old timer was hourly (+ up to 5 min random delay); the job runs every 4 ticks of the 15-min tick = hourly. No change in rate.
