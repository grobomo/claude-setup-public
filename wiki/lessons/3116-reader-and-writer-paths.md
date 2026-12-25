# Lesson: a path the scorer owns must not be the default of the scored user's writer (#3116)
Topics: security workers

The writer defaulted to /run/pain-rewards, which 0222 gave to another uid, so every pass failed. Default a writer to a dir its own user owns, and let an env var point elsewhere. Test the default with a temp XDG_STATE_HOME, and mutate the default back to prove the test bites.
