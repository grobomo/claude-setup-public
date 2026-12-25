# Lesson: a stale reading must reset a streak, not extend it (#3079)
Topics: testing

A "clean run" count only means something if every counted reading was fresh. Old input says nothing about now, so it resets the count and leaves last_pain_at alone. Test the three branches (fresh positive, zero margin, stale) and mutate the +1 and the <= 0 to prove the test bites.
