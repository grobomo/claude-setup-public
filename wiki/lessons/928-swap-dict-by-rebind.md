# Lesson: 928: swap a shared cache by rebinding, not clear()+update()

Source: #928, #920.

Lesson: `d.clear(); d.update(new)` leaves a gap where a reader sees `{}`. Build the new dict, then rebind the name in one assignment. To test it, subclass dict with a slow `update` so the mutant's gap is wide, and poll from a reader thread.
