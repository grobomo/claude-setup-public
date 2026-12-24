# Lesson: when folding a timer into the clock, put its time zone in the manifest "tz" key (#2569)
Topics: clock

A systemd timer's `OnCalendar=... America/Chicago` has no twin in a bare `"at"`, which uses the host zone. Add `"tz"` to the job manifest, and test it with a fixture tick at 09:59 and 10:00 local time (aware datetimes), so a dropped `at` or `tz` fails.
