# Lesson: name a timeout as a timeout, and do the one-card write first (#4022)
Topics: board

One message for three causes (rc 75, 124, 137) sent the reader to a rate limit when GraphQL had 4689 left; the sync had only run past its 20 s cap. Map each exit code to its own words. When a slow all-cards job may be cut off, run a one-card write first so the key effect lands inside the cap (`board promote N`).
