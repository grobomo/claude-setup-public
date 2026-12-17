# Lesson: reusing an opt-in login gate for a new app needs a refuse-to-start check (#1125)

The todo app's `LoginGate.valid()` returns True when no secret file is set (the gate is opt-in there). Copying that pattern into the social secretary would have shown private notes about friends to anyone if one environment variable went missing. The new server exits at start without `LOGIN_SECRET_FILE`, and a test checks it. Also: two apps on one host share cookies across ports, so the gate got a `cookie_name` option; a test checks one app's cookie does not open the other.

Check: when you reuse a gate, read what it does when it is off, and test the unset case.
