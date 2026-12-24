# Lesson: slot daily jobs by UTC time on two dates, not the raw 'at' (#2614)
Topics: clock

Two jobs at the same real moment in different zones share a tick, so convert 'at' plus 'tz' to UTC (no 'tz' = host zone). DST moves the UTC slot, so check a winter and a summer date and take the busiest.
