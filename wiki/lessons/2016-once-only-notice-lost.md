# Lesson: a once-only notice is lost on a session restart (#2016)
Topics: router

<!-- Index: Once-only notice lost on restart || a held card needs a queue item that stays -->
Under P0, three cards held by worker FLAGs reached the manager only through the Stop hook, which shows each flag once. Session restarts swallowed them and three workers idled for hours.

- A notice shown once lives in one session; a restart loses it.
- If a held item blocks work, queue an item that stays until the cause is gone (here a secretary p0 item per flag, key card:flag-time so a new flag raises again).
- Add a per-tick log line too, so the state is visible while it lasts.
