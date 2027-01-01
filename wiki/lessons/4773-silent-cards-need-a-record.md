# Lesson: a watch must know which items are actionable, or it can never be satisfied (#4773)
Topics: workers testing

If an alert counts items that by rule wait silently, no fix clears it. Keep a machine-written record of what is actionable and have the watch read it; test the user-only case past the threshold.
