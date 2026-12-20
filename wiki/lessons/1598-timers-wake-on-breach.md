# Lesson: a timer that runs a script and wakes the manager only on a breach needs a repeat stamp (#1598)
Topics: deploy-and-services workers

A wake source that reads "alarm active" fires on every tick while the alarm stays on. Stamp the typed set of metric names and re-type only when the set changes or a repeat window passes; write the stamp after the wake went out, not when the line is computed (a failed send-keys must not eat the wake).
