# Lesson: a limit that is off on one server must be off by default in code, or a fresh install silently differs (#1174)

The router capped open PRs per worker at 3 in code, while this server overrode it to 99 in the wake env only. A fresh install would have capped workers at 3 against the user's wish (comms #1148). Make the code default match the intended policy (0 = no cap) and keep the variable as an opt-in escape hatch. When a test relied on the old default, set the variable in the test instead of keeping the default.
