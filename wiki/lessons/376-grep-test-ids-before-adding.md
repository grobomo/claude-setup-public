# Lesson: grep the existing test IDs before you name a new check (#376)

In the comms-app suite every check starts with a short ID (SR1, NW2, ...). I picked "SR6" for a new search check by reading the nearby lines; the suite still passed, but its output then showed two different "SR6" lines. Nothing enforces unique IDs, so a duplicate only shows up as a confusing report later ("which SR6 failed?"). Counting the IDs first showed SR1-SR9 were taken, so the new check became SR10.

Check: `grep -oE 'check "SR[0-9]+' FILE | sort | uniq -c` shows each ID once.
