# Lesson: a hub client page must send the token, or the hub's 401 looks like "down" (#3275)
Topics: hub comms-app

A fetch that maps every non-200 to "no answer" hides a 401. When adding auth to a hub, grep every client (#1728). Test the fake hub with a 401 path so a dropped header fails a test.
