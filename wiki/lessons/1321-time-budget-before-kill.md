# Lesson: a batch job under a hard timeout needs its own smaller time budget (#1321)

Topics: testing deploy-and-services

A kill between "post" and "mark" posts twice next run. Stop starting new items before the kill (here 480 s vs 600 s), finish the one begun, and make the next tick resume. Also log a timeout (exit 124) on its own: a blip filter swallowed it silently.
