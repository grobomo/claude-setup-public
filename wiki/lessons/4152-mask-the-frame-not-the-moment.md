# Lesson: a live frame must hide a typed secret by masking the field, and a killed run's owner pid lets the next start clean up (#4152)
Topics: security

Skipping a frame after a secret field only hides that one moment: the next click() frame showed the value. Mask the field in every later frame (Playwright `mask`) and fail closed when the masked shot raises. SIGKILL skips atexit, so write the owner pid into meta.json and sweep in the next start(); treat only ESRCH as "gone".
