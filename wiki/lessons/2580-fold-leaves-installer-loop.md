# Lesson: a folded timer whose installer still copies and enables it comes back on deploy (#2580)
Topics: clock

retired-units.d removes the old unit, but install-continuous-work.sh then copies and enables every name in its own unit loop. Drop the name from that loop (and the unit files) in the same fold, or the timer returns on the next deploy.
