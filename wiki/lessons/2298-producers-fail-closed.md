# Lesson: a producer with an unknown source must fail, not guess (#2298)
Topics: deploy-and-services workers

Sensors treat a missing or bad input as "cannot show the pain gone". A producer must do the same: if a source (e.g. status blocks) is not configured, exit 1 with no output, so the writer keeps the old file. A guessed False would raise a false pain. Test the producer through its real sensor, not only its own output shape.
