# Lesson: a verdict-only pain reading must keep the sensor's hit lines or the cause is lost (#3341)
Topics: pain

A verdict "pain" alone says a sensor fired, not why. write-pain-readings now stores the sensor's first 5 stdout lines in "detail" (null when clean or stale), so the issue number of a bad post can be found later. Cap the lines so a noisy sensor cannot grow the store.
