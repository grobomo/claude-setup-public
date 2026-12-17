# Lesson: an alarm for "automation did nothing" needs its own dedup marker and the same gate as the automation (#997)

The refill alarm lives right after the filer, inside the "assign ran" branch, so stop-all, high limits and a failed board fetch never raise it. A marker file keeps it to one alert per starvation and is removed when the filer files again or nobody is starved 30 min. Test the quiet cases (stop-all, 20 min, second run) as hard as the loud one.
